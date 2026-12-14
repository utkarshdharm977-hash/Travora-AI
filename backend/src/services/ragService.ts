import crypto from 'node:crypto';
import type { DbClient } from '../db/client.ts';
import type { GuideType, InsiderGuide } from '../types.ts';

export const EMBEDDING_DIM = 768;

const GEMINI_EMBED_MODEL = 'gemini-embedding-001';
const GEMINI_GEN_MODELS = ['gemini-3.5-flash-lite', 'gemini-3.5-flash'] as const;

const STOPWORDS = new Set([
  'the', 'a', 'an', 'and', 'or', 'of', 'in', 'to', 'for', 'on', 'at', 'by', 'with',
  'is', 'are', 'was', 'be', 'from', 'that', 'this', 'it', 'as', 'ke', 'ki', 'ka', 'mein',
]);

const CASUAL_NON_TRAVEL_PATTERN =
  /^(?:hi+|hello+|hey+|hlo+|kkrh|hlw|ok+|okay|okh|hmm+|lol|bro|bhai|haan|ha|nahi|na|bye|gm|gn|thanks?|thx|test|testing|asdf|qwerty|abc|xyz|\W+)$/i;

const TRAVEL_OR_THREAT_HINT_PATTERN =
  /\b(scam|fraud|upi|qr|pin|otp|refund|collect|pay|paytm|gpay|phonepe|vpa|aadhar|aadhaar|passport|pan|license|dl|id|advance|deposit|token|cash|bill|receipt|gst|vip|backdoor|bypass|agent|tout|pass|darshan|ticket|permit|scooter|activa|scooty|bike|cab|taxi|auto|rickshaw|boat|shikara|houseboat|rafting|paragliding|gondola|hotel|villa|hostel|stay|room|booking|rent|rental|price|rate|quote|fare|charge|inr|rs|rupee|goa|manali|ujjain|jaipur|udaipur|ladakh|leh|kerala|rishikesh|kashmir|shimla|varanasi|mahakal)\b/i;

export interface RagServiceOptions {
  geminiApiKey?: string;
  useLiveAi?: boolean;
  fetchImpl?: typeof fetch;
}

export function tokenize(text: string): string[] {
  return text
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .split(/\s+/)
    .filter((token) => token.length > 1 && !STOPWORDS.has(token));
}

export function normalizeVector(vec: number[]): number[] {
  let norm = 0;
  for (let i = 0; i < vec.length; i++) {
    norm += vec[i] * vec[i];
  }
  norm = Math.sqrt(norm);
  if (norm === 0) return vec.slice();
  return vec.map((v) => Number((v / norm).toFixed(6)));
}

/**
 * Deterministic 768-dim feature-hashing fallback embedding for offline/unit-test use.
 * Production paths use `gemini-embedding-001` via `embedText()`.
 */
export function computeEmbedding(text: string): number[] {
  const vec = new Float64Array(EMBEDDING_DIM);
  const tokens = tokenize(text);
  if (tokens.length === 0) {
    return Array.from(vec);
  }

  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i];
    addTokenToVector(vec, token, 1.0);
    if (i + 1 < tokens.length) {
      addTokenToVector(vec, `${token}_${tokens[i + 1]}`, 0.7);
    }
  }

  return normalizeVector(Array.from(vec));
}

function addTokenToVector(vec: Float64Array, term: string, weight: number): void {
  const digest = crypto.createHash('sha256').update(term).digest();
  const bucket = digest.readUInt16BE(0) % EMBEDDING_DIM;
  const sign = (digest[2] & 1) === 0 ? 1 : -1;
  vec[bucket] += sign * weight;
}

export function cosineSimilarity(a: number[], b: number[]): number {
  const len = Math.min(a.length, b.length);
  let dot = 0;
  let normA = 0;
  let normB = 0;
  for (let i = 0; i < len; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  if (normA === 0 || normB === 0) return 0;
  return dot / (Math.sqrt(normA) * Math.sqrt(normB));
}

function formatPgVector(vec: number[]): string {
  return `[${vec.join(',')}]`;
}

interface RagRow extends Record<string, unknown> {
  id: string;
  destination: string;
  title: string;
  type: GuideType;
  summary: string;
  action_advice: string;
  source_ref: string;
  tags_json: string;
  embedding_json: string;
  embedding?: unknown;
  pg_cosine?: number;
}

export interface TariffBenchmark {
  id: string;
  city_key: string;
  item: string;
  keywords: string[];
  min_inr: number;
  max_inr: number;
  unit: string;
  authority: string;
}

export type ThreatVerdict =
  | 'CRITICAL SCAM ALERT'
  | 'HIGH SCAM RISK'
  | 'MODERATE CAUTION'
  | 'LOW RISK · VERIFY RECEIPT'
  | 'NO THREAT SIGNAL · ENTER QUOTE / MSG';

export interface RagThreatAnalysis {
  risk_score: number;
  verdict: ThreatVerdict;
  destination: string;
  is_relevant?: boolean;
  breakdown: {
    payment: number;
    pricing: number;
    identity: number;
    touting: number;
  };
  extracted_entities: {
    quoted_amount: number | null;
    matched_item: string | null;
    fair_range: string | null;
    overcharge_percent: number | null;
    upi_vpa: string | null;
    upi_payee: string | null;
    urls: string[];
  };
  red_flags: string[];
  safety_actions: string[];
  counter_script_en: string;
  counter_script_hi: string;
  cyber_report_template: string;
  citations: InsiderGuide[];
  tariffs: Array<{ item: string; fair_rate: string; min_inr: number; max_inr: number; unit: string; authority: string }>;
  engine: string;
}

export interface RagGroundedAnswer {
  query: string;
  destination: string;
  confidence: number;
  answer: string;
  citations: InsiderGuide[];
  tariffs: Array<{ item: string; fair_rate: string; min_inr: number; max_inr: number; unit: string; authority: string }>;
  source?: string;
}

const CITY_TARIFF_BENCHMARKS: TariffBenchmark[] = [
  {
    id: 'tf-goa-scooter',
    city_key: 'goa',
    item: 'Activa / Scooter Rental',
    keywords: ['scooter', 'activa', 'scooty', 'bike', '2 wheeler', 'two wheeler'],
    min_inr: 350,
    max_inr: 500,
    unit: '/ 24h',
    authority: 'Goa Rental Union',
  },
  {
    id: 'tf-goa-taxi',
    city_key: 'goa',
    item: 'Airport / Point Cab',
    keywords: ['taxi', 'cab', 'airport', 'drop', 'pickup', 'calangute', 'baga', 'anjuna'],
    min_inr: 900,
    max_inr: 1500,
    unit: '/ trip',
    authority: 'GoaMiles / Prepaid Counter',
  },
  {
    id: 'tf-goa-water',
    city_key: 'goa',
    item: 'Water-Sports Combo (5 Rides)',
    keywords: ['parasailing', 'jet ski', 'watersports', 'water sports', 'banana ride', 'combo'],
    min_inr: 1200,
    max_inr: 1800,
    unit: '/ person',
    authority: 'GTDC Approved Kiosk',
  },
  {
    id: 'tf-manali-cab',
    city_key: 'manali',
    item: 'Solang / Local Union Cab',
    keywords: ['cab', 'taxi', 'solang', 'atal', 'rohtang', 'sumo', 'innova'],
    min_inr: 1800,
    max_inr: 2400,
    unit: '/ day',
    authority: 'Himachal Taxi Union',
  },
  {
    id: 'tf-manali-para',
    city_key: 'manali',
    item: 'Paragliding (Union Certified)',
    keywords: ['paragliding', 'gliding', 'fly', 'dobhi', 'solang'],
    min_inr: 1800,
    max_inr: 3200,
    unit: '/ flight',
    authority: 'HP Tourism Aero Board',
  },
  {
    id: 'tf-manali-snow',
    city_key: 'manali',
    item: 'Snow Suit & Boots Rent',
    keywords: ['snow', 'suit', 'boots', 'jacket', 'gloves'],
    min_inr: 250,
    max_inr: 400,
    unit: '/ day',
    authority: 'Solang Dress Union',
  },
  {
    id: 'tf-jaipur-auto',
    city_key: 'jaipur',
    item: 'City Auto / E-Rickshaw',
    keywords: ['auto', 'rickshaw', 'tuk tuk', 'tuktuk', 'cab'],
    min_inr: 60,
    max_inr: 160,
    unit: '/ ride',
    authority: 'JCTSL / Metered Auto',
  },
  {
    id: 'tf-jaipur-tuktuk',
    city_key: 'jaipur',
    item: 'Half-Day Heritage Tuk-Tuk',
    keywords: ['tour', 'half day', 'amer', 'hawa mahal', 'sightseeing'],
    min_inr: 700,
    max_inr: 1000,
    unit: '/ 4h',
    authority: 'RTDC Fair Tariff',
  },
  {
    id: 'tf-ujjain-darshan',
    city_key: 'ujjain',
    item: 'Mahakal Bhasma Aarti / Shigra Pass',
    keywords: ['bhasma', 'aarti', 'darshan', 'mahakal', 'vip', 'pass', 'temple'],
    min_inr: 0,
    max_inr: 250,
    unit: '/ person',
    authority: 'shrimahakaleshwar.com',
  },
  {
    id: 'tf-ujjain-auto',
    city_key: 'ujjain',
    item: 'E-Rickshaw Point-to-Point',
    keywords: ['auto', 'rickshaw', 'e-rickshaw', 'ghat', 'station'],
    min_inr: 20,
    max_inr: 60,
    unit: '/ seat',
    authority: 'Ujjain Municipal Rate',
  },
  {
    id: 'tf-varanasi-boat',
    city_key: 'varanasi',
    item: 'Shared / Private Ghat Boat',
    keywords: ['boat', 'ghat', 'aarti', 'assi', 'dashashwamedh'],
    min_inr: 150,
    max_inr: 350,
    unit: '/ person',
    authority: 'Varanasi Nagar Nigam',
  },
  {
    id: 'tf-ladakh-bike',
    city_key: 'ladakh',
    item: 'Himalayan / Adventure Bike',
    keywords: ['bike', 'himalayan', 'enfield', 'scooter', 'rental'],
    min_inr: 1600,
    max_inr: 2200,
    unit: '/ day',
    authority: 'Leh Bike Rental Union',
  },
  {
    id: 'tf-kerala-boat',
    city_key: 'kerala',
    item: 'Shared Shikara / Ferry Ride',
    keywords: ['shikara', 'houseboat', 'boat', 'alleppey', 'ferry'],
    min_inr: 500,
    max_inr: 900,
    unit: '/ hour',
    authority: 'DTPC Alleppey',
  },
  {
    id: 'tf-rishikesh-raft',
    city_key: 'rishikesh',
    item: '16 km Ganga Rafting (Certified)',
    keywords: ['rafting', 'raft', 'ganga', 'shivpuri'],
    min_inr: 600,
    max_inr: 1000,
    unit: '/ person',
    authority: 'Uttarakhand Tourism',
  },
  {
    id: 'tf-kashmir-gondola',
    city_key: 'kashmir',
    item: 'Gulmarg Gondola Phase 1',
    keywords: ['gondola', 'cable', 'phase', 'gulmarg', 'shikara', 'pony'],
    min_inr: 740,
    max_inr: 950,
    unit: '/ person',
    authority: 'JKCCC Official Portal',
  },
];

const DEFAULT_TARIFFS: TariffBenchmark[] = [
  {
    id: 'tf-def-auto',
    city_key: 'default',
    item: 'Local Auto / App Cab (5 km)',
    keywords: ['auto', 'cab', 'taxi', 'rickshaw'],
    min_inr: 80,
    max_inr: 180,
    unit: '/ trip',
    authority: 'Official Meter / Ola-Uber',
  },
  {
    id: 'tf-def-rental',
    city_key: 'default',
    item: 'Scooter / Two-Wheeler Rent',
    keywords: ['scooter', 'bike', 'activa', 'rental'],
    min_inr: 400,
    max_inr: 600,
    unit: '/ 24h',
    authority: 'Verified Rental + Masked ID',
  },
  {
    id: 'tf-def-pass',
    city_key: 'default',
    item: 'Monument / Temple Entry Pass',
    keywords: ['pass', 'ticket', 'darshan', 'vip', 'entry'],
    min_inr: 50,
    max_inr: 500,
    unit: '/ person',
    authority: 'Govt Counter / Official App',
  },
];

function resolveCityKey(destination?: string): string {
  const lower = (destination ?? '').toLowerCase();
  if (lower.includes('goa')) return 'goa';
  if (lower.includes('manali') || lower.includes('shimla') || lower.includes('kasol')) return 'manali';
  if (lower.includes('jaipur') || lower.includes('udaipur')) return 'jaipur';
  if (lower.includes('ujjain')) return 'ujjain';
  if (lower.includes('varanasi') || lower.includes('kashi')) return 'varanasi';
  if (lower.includes('ladakh') || lower.includes('leh')) return 'ladakh';
  if (lower.includes('kerala') || lower.includes('alleppey') || lower.includes('kochi')) return 'kerala';
  if (lower.includes('rishikesh') || lower.includes('haridwar')) return 'rishikesh';
  if (lower.includes('kashmir') || lower.includes('gulmarg') || lower.includes('srinagar')) return 'kashmir';
  return 'default';
}

function extractAmounts(text: string): number[] {
  const amounts: number[] = [];
  const rupeePattern = /(?:₹|rs\.?|inr)\s*(\d+(?:,\d{3})*(?:\.\d+)?)\s*(k)?/gi;
  let match: RegExpExecArray | null;
  while ((match = rupeePattern.exec(text)) !== null) {
    const rawNum = Number(match[1].replace(/,/g, ''));
    if (Number.isFinite(rawNum) && rawNum > 0) {
      amounts.push(match[2] ? rawNum * 1000 : rawNum);
    }
  }
  if (amounts.length === 0) {
    const plainNumbers = text.match(/\b(\d{3,6})\b/g) ?? [];
    for (const token of plainNumbers) {
      const n = Number(token);
      if (Number.isFinite(n) && n >= 50 && n <= 200000 && !(n >= 2020 && n <= 2030)) {
        amounts.push(n);
      }
    }
  }
  return amounts;
}

function parseUpiPayload(text: string): { vpa: string | null; payee: string | null; amount: number | null } {
  const upiMatch = text.match(/upi:\/\/pay\?[^\s]+/i);
  if (upiMatch) {
    try {
      const url = new URL(upiMatch[0]);
      const vpa = url.searchParams.get('pa');
      const payee = url.searchParams.get('pn');
      const am = Number(url.searchParams.get('am'));
      return {
        vpa: vpa?.trim() || null,
        payee: payee?.trim() || null,
        amount: Number.isFinite(am) && am > 0 ? am : null,
      };
    } catch {
      // ignore malformed URL
    }
  }
  const vpaMatch = text.match(/\b([a-z0-9._-]{2,}@[a-z]{2,})\b/i);
  return {
    vpa: vpaMatch ? vpaMatch[1] : null,
    payee: null,
    amount: null,
  };
}

function isCasualNonTravelInput(raw: string, hasSignal: boolean): boolean {
  if (hasSignal) return false;
  const trimmed = raw.trim();
  if (CASUAL_NON_TRAVEL_PATTERN.test(trimmed)) return true;
  const tokens = tokenize(trimmed);
  if (tokens.length === 0) return true;
  if (tokens.length <= 2 && !TRAVEL_OR_THREAT_HINT_PATTERN.test(trimmed)) {
    return true;
  }
  return false;
}

interface LlmThreatJson {
  is_relevant?: boolean;
  risk_score?: number;
  breakdown?: {
    payment?: number;
    pricing?: number;
    identity?: number;
    touting?: number;
  };
  red_flags?: string[];
  safety_actions?: string[];
  counter_script_en?: string;
  counter_script_hi?: string;
}

export class RagService {
  private readonly db: DbClient;
  private readonly geminiApiKey: string;
  private readonly useLiveAi: boolean;
  private readonly fetchImpl: typeof fetch;

  constructor(db: DbClient, options: RagServiceOptions = {}) {
    this.db = db;
    this.geminiApiKey = (options.geminiApiKey ?? process.env.GEMINI_API_KEY ?? '').trim();
    this.useLiveAi =
      options.useLiveAi ?? (Boolean(this.geminiApiKey) && !process.env.NODE_TEST_CONTEXT);
    this.fetchImpl = options.fetchImpl ?? fetch;
  }

  private async embedText(
    text: string,
    taskType: 'RETRIEVAL_DOCUMENT' | 'RETRIEVAL_QUERY',
  ): Promise<{ vector: number[]; provider: 'gemini-embedding-001' | 'hash-fallback' }> {
    const clean = text.trim();
    if (!clean) {
      return { vector: new Array(EMBEDDING_DIM).fill(0), provider: 'hash-fallback' };
    }

    if (this.useLiveAi && this.geminiApiKey) {
      try {
        const resp = await this.fetchImpl(
          `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_EMBED_MODEL}:embedContent`,
          {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': this.geminiApiKey,
            },
            body: JSON.stringify({
              content: { parts: [{ text: clean }] },
              taskType,
              outputDimensionality: EMBEDDING_DIM,
            }),
            signal: AbortSignal.timeout(6000),
          },
        );
        if (resp.ok) {
          const data = (await resp.json()) as { embedding?: { values?: number[] } };
          const values = data.embedding?.values;
          if (Array.isArray(values) && values.length === EMBEDDING_DIM) {
            return { vector: normalizeVector(values), provider: 'gemini-embedding-001' };
          }
        }
      } catch {
        // Fallback smoothly to deterministic embedding when offline or rate-limited
      }
    }

    return { vector: computeEmbedding(clean), provider: 'hash-fallback' };
  }

  private async generateWithGemini<T>(
    systemPrompt: string,
    userPrompt: string,
    expectJson: boolean,
  ): Promise<T | string | null> {
    if (!this.useLiveAi || !this.geminiApiKey) return null;

    for (const model of GEMINI_GEN_MODELS) {
      try {
        const resp = await this.fetchImpl(
          `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
          {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': this.geminiApiKey,
            },
            body: JSON.stringify({
              systemInstruction: { parts: [{ text: systemPrompt }] },
              contents: [{ role: 'user', parts: [{ text: userPrompt }] }],
              generationConfig: expectJson
                ? { responseMimeType: 'application/json', temperature: 0.2, maxOutputTokens: 650 }
                : { temperature: 0.25, maxOutputTokens: 650 },
            }),
            signal: AbortSignal.timeout(12000),
          },
        );
        if (!resp.ok) continue;
        const data = (await resp.json()) as {
          candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
        };
        const text = data.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
        if (!text) continue;
        if (!expectJson) return text;

        const cleaned = text.replace(/^```json\s*/i, '').replace(/```$/i, '').trim();
        return JSON.parse(cleaned) as T;
      } catch {
        // try next Gemini model
      }
    }

    return null;
  }

  async addGuide(input: {
    id?: string;
    destination: string;
    title: string;
    type: GuideType;
    summary: string;
    action_advice: string;
    source_ref: string;
    tags: string[];
  }): Promise<InsiderGuide> {
    const id = input.id ?? `rag-${crypto.randomUUID().slice(0, 8)}`;
    const documentText = [
      input.destination,
      input.title,
      input.type,
      input.summary,
      input.action_advice,
      ...input.tags,
    ].join(' ');
    const { vector: embedding } = await this.embedText(documentText, 'RETRIEVAL_DOCUMENT');
    const now = new Date().toISOString();

    if (this.db.dialect === 'postgres') {
      await this.db.execute(
        `INSERT INTO rag_guides
         (id, destination, title, type, summary, action_advice, source_ref, tags_json, embedding_json, embedding, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?::vector, ?)
         ON CONFLICT (id) DO UPDATE SET
           destination = EXCLUDED.destination,
           title = EXCLUDED.title,
           type = EXCLUDED.type,
           summary = EXCLUDED.summary,
           action_advice = EXCLUDED.action_advice,
           source_ref = EXCLUDED.source_ref,
           tags_json = EXCLUDED.tags_json,
           embedding_json = EXCLUDED.embedding_json,
           embedding = EXCLUDED.embedding`,
        [
          id,
          input.destination,
          input.title,
          input.type,
          input.summary,
          input.action_advice,
          input.source_ref,
          JSON.stringify(input.tags),
          JSON.stringify(embedding),
          formatPgVector(embedding),
          now,
        ],
      );
    } else {
      await this.db.execute(
        `INSERT INTO rag_guides
         (id, destination, title, type, summary, action_advice, source_ref, tags_json, embedding_json, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (id) DO UPDATE SET
           destination = EXCLUDED.destination,
           title = EXCLUDED.title,
           type = EXCLUDED.type,
           summary = EXCLUDED.summary,
           action_advice = EXCLUDED.action_advice,
           source_ref = EXCLUDED.source_ref,
           tags_json = EXCLUDED.tags_json,
           embedding_json = EXCLUDED.embedding_json`,
        [
          id,
          input.destination,
          input.title,
          input.type,
          input.summary,
          input.action_advice,
          input.source_ref,
          JSON.stringify(input.tags),
          JSON.stringify(embedding),
          now,
        ],
      );
    }

    return {
      id,
      destination: input.destination,
      title: input.title,
      type: input.type,
      summary: input.summary,
      action_advice: input.action_advice,
      source_ref: input.source_ref,
      tags: input.tags,
    };
  }

  /**
   * Re-embeds any rag_guides rows missing a 768-dim embedding (or NULL pgvector column),
   * or all rows when `forceReembed` is true.
   */
  async backfillEmbeddings(forceReembed = false): Promise<number> {
    const rows = await this.db.query<RagRow>('SELECT * FROM rag_guides');
    let updated = 0;

    for (const row of rows) {
      let existingVec: unknown = [];
      try {
        existingVec = JSON.parse(row.embedding_json);
      } catch {
        existingVec = [];
      }
      const needsDimUpgrade = !Array.isArray(existingVec) || existingVec.length !== EMBEDDING_DIM;
      const needsPgVector = this.db.dialect === 'postgres' && (row.embedding === null || row.embedding === undefined);

      if (!forceReembed && !needsDimUpgrade && !needsPgVector) {
        continue;
      }

      const tags = JSON.parse(row.tags_json || '[]') as string[];
      const documentText = [
        row.destination,
        row.title,
        row.type,
        row.summary,
        row.action_advice,
        ...tags,
      ].join(' ');
      const { vector: embedding } = await this.embedText(documentText, 'RETRIEVAL_DOCUMENT');

      if (this.db.dialect === 'postgres') {
        await this.db.execute(
          `UPDATE rag_guides SET embedding_json = ?, embedding = ?::vector WHERE id = ?`,
          [JSON.stringify(embedding), formatPgVector(embedding), row.id],
        );
      } else {
        await this.db.execute(
          `UPDATE rag_guides SET embedding_json = ? WHERE id = ?`,
          [JSON.stringify(embedding), row.id],
        );
      }
      updated++;
    }

    return updated;
  }

  async countGuides(): Promise<number> {
    const row = await this.db.queryOne<{ cnt: number | string }>('SELECT COUNT(*) AS cnt FROM rag_guides');
    return Number(row?.cnt ?? 0);
  }

  async search(params: {
    query?: string;
    destination?: string;
    type?: GuideType;
    limit?: number;
    minSimilarity?: number;
  }): Promise<InsiderGuide[]> {
    const q = (params.query ?? '').trim();
    const rawDest = (params.destination ?? '').trim().toLowerCase();
    const destFilter = rawDest.split(',')[0].trim();
    const embeddedQuery = q
      ? await this.embedText(`${q} ${destFilter}`.trim(), 'RETRIEVAL_QUERY')
      : null;
    const queryEmbedding = embeddedQuery?.vector ?? null;
    const isSemanticProvider = embeddedQuery?.provider === 'gemini-embedding-001';
    const queryTokens = new Set(tokenize(q));
    const limit = Math.min(Math.max(params.limit ?? 8, 1), 30);

    const rows =
      this.db.dialect === 'postgres' && queryEmbedding
        ? await this.db.query<RagRow>(
            `SELECT id, destination, title, type, summary, action_advice, source_ref, tags_json, embedding_json,
                    CASE WHEN embedding IS NOT NULL THEN (1 - (embedding <=> ?::vector)) ELSE NULL END AS pg_cosine
             FROM rag_guides`,
            [formatPgVector(queryEmbedding)],
          )
        : await this.db.query<RagRow>('SELECT * FROM rag_guides');

    const minSim =
      params.minSimilarity ?? (q ? (isSemanticProvider ? 0.42 : 0.15) : 0);

    const scored = rows
      .filter((row) => {
        if (params.type && row.type !== params.type) return false;
        if (destFilter && !row.destination.toLowerCase().includes(destFilter)) {
          const tags = JSON.parse(row.tags_json) as string[];
          if (!tags.some((t) => t.toLowerCase().includes(destFilter))) {
            return false;
          }
        }
        return true;
      })
      .map((row) => {
        const tags = JSON.parse(row.tags_json) as string[];
        const embedding = JSON.parse(row.embedding_json) as number[];

        let score = 0.78;
        if (queryEmbedding) {
          const cos =
            typeof row.pg_cosine === 'number'
              ? Math.max(0, row.pg_cosine)
              : embedding.length === queryEmbedding.length
                ? Math.max(0, cosineSimilarity(queryEmbedding, embedding))
                : 0;
          const haystack = `${row.destination} ${row.title} ${row.summary} ${row.action_advice} ${tags.join(' ')}`.toLowerCase();
          let exactHits = 0;
          for (const tok of queryTokens) {
            if (haystack.includes(tok)) exactHits++;
          }
          const lexicalRatio = queryTokens.size > 0 ? exactHits / queryTokens.size : 0;
          const destBoost =
            destFilter && row.destination.toLowerCase().includes(destFilter) ? 0.08 : 0;

          if (isSemanticProvider) {
            score = Math.min(0.99, Number((cos * 0.84 + lexicalRatio * 0.1 + destBoost).toFixed(4)));
          } else {
            score = Math.min(0.99, Number((cos * 0.55 + lexicalRatio * 0.45 + destBoost).toFixed(4)));
          }
        }

        const guide: InsiderGuide = {
          id: row.id,
          destination: row.destination,
          title: row.title,
          type: row.type,
          summary: row.summary,
          action_advice: row.action_advice,
          source_ref: row.source_ref,
          tags,
          similarity_score: score,
        };
        return guide;
      })
      .filter((guide) => !q || (guide.similarity_score ?? 0) >= minSim);

    scored.sort((a, b) => (b.similarity_score ?? 0) - (a.similarity_score ?? 0));
    return scored.slice(0, limit);
  }

  getTariffsForDestination(destination?: string): Array<{
    item: string;
    fair_rate: string;
    min_inr: number;
    max_inr: number;
    unit: string;
    authority: string;
  }> {
    const cityKey = resolveCityKey(destination);
    const list = CITY_TARIFF_BENCHMARKS.filter((b) => b.city_key === cityKey);
    const active = list.length > 0 ? list : DEFAULT_TARIFFS;
    return active.map((b) => ({
      item: b.item,
      fair_rate: b.min_inr === 0 ? `Free – ₹${b.max_inr} ${b.unit}` : `₹${b.min_inr} – ₹${b.max_inr} ${b.unit}`,
      min_inr: b.min_inr,
      max_inr: b.max_inr,
      unit: b.unit,
      authority: b.authority,
    }));
  }

  async analyzeThreat(params: {
    text: string;
    destination?: string;
  }): Promise<RagThreatAnalysis> {
    const raw = params.text.trim();
    const lower = raw.toLowerCase();
    const destination = params.destination?.trim() || 'India';
    const cityKey = resolveCityKey(destination);
    const tariffs = this.getTariffsForDestination(destination);

    const upi = parseUpiPayload(raw);
    const extractedAmounts = extractAmounts(raw);
    const quotedAmount = upi.amount ?? (extractedAmounts.length > 0 ? extractedAmounts[0] : null);
    const urlMatches = raw.match(/https?:\/\/[^\s]+|\b[a-z0-9-]+\.(?:com|in|xyz|top|apk|ly|co)\b[^\s]*/gi) ?? [];

    const cityBenchmarks = CITY_TARIFF_BENCHMARKS.filter((b) => b.city_key === cityKey);
    const pool = [...cityBenchmarks, ...DEFAULT_TARIFFS];
    let matchedBenchmark: TariffBenchmark | null = null;
    for (const bench of pool) {
      if (bench.keywords.some((kw) => lower.includes(kw))) {
        matchedBenchmark = bench;
        break;
      }
    }

    let paymentRisk = 5;
    let pricingRisk = 5;
    let identityRisk = 5;
    let toutingRisk = 5;

    const redFlags: string[] = [];
    const safetyActions: string[] = [];
    let hasRuleHit = false;

    // 1. Identity / Original Document Risk
    if (/\b(aadhar|aadhaar|passport|pan card|original id|original document|driving license)\b/i.test(lower)) {
      hasRuleHit = true;
      identityRisk = 92;
      redFlags.push('Demands original Govt ID (Aadhaar/Passport/DL) — illegal retention & identity misuse risk.');
      safetyActions.push('Share only UIDAI Masked Aadhaar (last 4 digits) or DigiLocker PDF with watermark.');
    }

    // 2. Payment / UPI / Advance Fraud Risk
    if (/\b(pin|otp|refund|cashback|receive money|collect request|scan to receive)\b/i.test(lower)) {
      hasRuleHit = true;
      paymentRisk = Math.max(paymentRisk, 96);
      redFlags.push('UPI Refund/PIN Trap — you NEVER enter UPI PIN or scan QR to receive money.');
      safetyActions.push('Decline collect request immediately and report handle on 1930 Cyber Helpline.');
    }
    if (/\b(advance|deposit|token|booking amount|paytm now|urgent|last slot|pay before)\b/i.test(lower) || upi.vpa) {
      hasRuleHit = true;
      paymentRisk = Math.max(paymentRisk, upi.vpa ? 78 : 70);
      redFlags.push(
        upi.vpa
          ? `Requests upfront UPI payment to "${upi.vpa}" before physical/counter verification.`
          : 'Pressures for upfront advance/token transfer before physical verification.',
      );
      safetyActions.push('Verify property/vendor in person or book via GST-invoiced official portal only.');
    }
    if (/\b(cash only|no bill|no receipt|meter broken|without gst)\b/i.test(lower)) {
      hasRuleHit = true;
      paymentRisk = Math.max(paymentRisk, 62);
      redFlags.push('Refuses official meter or GST receipt — blocks dispute & chargeback evidence.');
      safetyActions.push('Insist on itemized receipt/meter fare or switch to GoaMiles/Uber/official kiosk.');
    }

    // 3. Touting & Phishing Links
    if (/\b(vip|backdoor|bypass|agent|special pass|no queue|shortcut|closed today|govt counter closed)\b/i.test(lower)) {
      hasRuleHit = true;
      toutingRisk = Math.max(toutingRisk, 86);
      redFlags.push('Claims unofficial "VIP/bypass" or says official spot is closed — classic tourist tout script.');
      safetyActions.push('Verify status directly at the official government counter or official portal.');
    }
    if (urlMatches.some((u) => /\.(apk|xyz|top|click)|bit\.ly|tinyurl|wa\.me/i.test(u))) {
      hasRuleHit = true;
      toutingRisk = Math.max(toutingRisk, 92);
      redFlags.push(`Suspicious shortlink/APK URL detected (${urlMatches[0]}) — potential phishing trap.`);
      safetyActions.push('Do NOT install APKs or enter card/UPI credentials on unverified shortlinks.');
    }

    // 4. Price Gouging Check vs City Tariff Benchmark
    let overchargePercent: number | null = null;
    let fairRange: string | null = null;
    if (matchedBenchmark) {
      fairRange =
        matchedBenchmark.min_inr === 0
          ? `Free – ₹${matchedBenchmark.max_inr} ${matchedBenchmark.unit}`
          : `₹${matchedBenchmark.min_inr} – ₹${matchedBenchmark.max_inr} ${matchedBenchmark.unit}`;
      if (quotedAmount !== null && matchedBenchmark.max_inr > 0 && quotedAmount > matchedBenchmark.max_inr) {
        hasRuleHit = true;
        overchargePercent = Math.round(((quotedAmount - matchedBenchmark.max_inr) / matchedBenchmark.max_inr) * 100);
        pricingRisk = Math.min(95, Math.max(40, 35 + Math.round(overchargePercent * 0.45)));
        redFlags.push(
          `Quoted ₹${quotedAmount.toFixed(0)} for ${matchedBenchmark.item} is +${overchargePercent}% above fair ${matchedBenchmark.authority} rate (${fairRange}).`,
        );
        safetyActions.push(`Negotiate near ${fairRange} or use ${matchedBenchmark.authority}.`);
      } else if (quotedAmount !== null && matchedBenchmark.max_inr === 0 && quotedAmount > 250) {
        hasRuleHit = true;
        overchargePercent = 100;
        pricingRisk = 88;
        redFlags.push(`Official ${matchedBenchmark.item} is Free/₹250 max on ${matchedBenchmark.authority}; ₹${quotedAmount} is tout markup.`);
      }
    } else if (quotedAmount !== null && quotedAmount >= 1500 && /\b(scooter|auto|cab|taxi|pass|darshan|boat)\b/i.test(lower)) {
      hasRuleHit = true;
      pricingRisk = 65;
      redFlags.push(`High quote ₹${quotedAmount.toFixed(0)} detected — cross-check official union tariff board before paying.`);
    }

    const hasDeterministicSignal =
      hasRuleHit ||
      quotedAmount !== null ||
      upi.vpa !== null ||
      urlMatches.length > 0 ||
      matchedBenchmark !== null ||
      TRAVEL_OR_THREAT_HINT_PATTERN.test(lower);

    // Input Guard: reject casual chat / gibberish like "kkrh" before hitting vector citations
    if (isCasualNonTravelInput(raw, hasDeterministicSignal)) {
      return {
        risk_score: 0,
        verdict: 'NO THREAT SIGNAL · ENTER QUOTE / MSG',
        destination,
        is_relevant: false,
        breakdown: { payment: 0, pricing: 0, identity: 0, touting: 0 },
        extracted_entities: {
          quoted_amount: null,
          matched_item: null,
          fair_range: null,
          overcharge_percent: null,
          upi_vpa: null,
          upi_payee: null,
          urls: [],
        },
        red_flags: ['Please enter a driver quote, rental rule, UPI link, or suspicious vendor message to scan.'],
        safety_actions: ['Example: "Scooter ₹1500/day + leave original Aadhar card" or paste a UPI QR payload.'],
        counter_script_en: 'Verification tip: Paste an actual quote, link, or vendor chat so Scam RAG can evaluate risk.',
        counter_script_hi: 'Tip: Kripya kisi driver ka rate, rental rule, UPI link ya message paste karein scan karne ke liye.',
        cyber_report_template: `No threat scan performed for casual/non-travel input: "${raw}".`,
        citations: [],
        tariffs,
        engine: this.useLiveAi
          ? `${this.db.dialect === 'postgres' ? 'PGVector' : 'Vector'} Gemini RAG · Input Guard`
          : 'Vector RAG · Input Guard',
      };
    }

    // Retrieve top grounded RAG docs with minimum similarity threshold
    const minSim = this.useLiveAi ? 0.45 : 0.18;
    let citations = await this.search({
      query: raw,
      destination: cityKey === 'default' ? undefined : destination,
      limit: 3,
      minSimilarity: minSim,
    });
    if (citations.length === 0) {
      citations = await this.search({ query: raw, limit: 3, minSimilarity: minSim });
    }

    // LLM-grounded threat synthesis when live Gemini is enabled
    const llmResult = await this.generateWithGemini<LlmThreatJson>(
      [
        'You are Travora AI Scam & UPI Shield Analyst for Indian travelers.',
        'Evaluate the user-submitted vendor quote, rental rule, UPI link, or WhatsApp message strictly grounded in the retrieved RAG intelligence and city tariff benchmarks.',
        'Return ONLY valid JSON with keys:',
        '{ "is_relevant": boolean, "risk_score": number(0-99), "breakdown": { "payment": number(0-99), "pricing": number(0-99), "identity": number(0-99), "touting": number(0-99) }, "red_flags": string[], "safety_actions": string[], "counter_script_en": string, "counter_script_hi": string }',
        'If the input is casual chatter/gibberish unrelated to travel, payments, quotes, rentals, permits, or scams, set "is_relevant": false and "risk_score": 0.',
        'If rule-based signals or retrieved RAG guides indicate a scam/overcharge/ID trap, preserve those red flags and provide specific, polite counter-scripts in English and natural Hinglish.',
      ].join('\n'),
      JSON.stringify({
        destination,
        submitted_text: raw,
        deterministic_entities: {
          quoted_amount: quotedAmount,
          matched_item: matchedBenchmark?.item ?? null,
          fair_range: fairRange,
          overcharge_percent: overchargePercent,
          upi_vpa: upi.vpa,
          urls: urlMatches,
        },
        rule_red_flags: redFlags,
        city_tariffs: tariffs,
        retrieved_rag_citations: citations.map((c, idx) => ({
          ref: `[${idx + 1}]`,
          title: c.title,
          type: c.type,
          destination: c.destination,
          summary: c.summary,
          action_advice: c.action_advice,
          similarity_score: c.similarity_score,
        })),
      }),
      true,
    );

    if (llmResult && typeof llmResult === 'object') {
      if (llmResult.is_relevant === false && !hasRuleHit && quotedAmount === null && !upi.vpa && urlMatches.length === 0) {
        return {
          risk_score: 0,
          verdict: 'NO THREAT SIGNAL · ENTER QUOTE / MSG',
          destination,
          is_relevant: false,
          breakdown: { payment: 0, pricing: 0, identity: 0, touting: 0 },
          extracted_entities: {
            quoted_amount: null,
            matched_item: null,
            fair_range: null,
            overcharge_percent: null,
            upi_vpa: null,
            upi_payee: null,
            urls: [],
          },
          red_flags: llmResult.red_flags?.length
            ? llmResult.red_flags
            : ['Input does not look like a travel quote, UPI link, or vendor message.'],
          safety_actions: llmResult.safety_actions?.length
            ? llmResult.safety_actions
            : ['Paste a driver quote, rental rule, UPI QR/handle, or suspicious message to scan.'],
          counter_script_en: llmResult.counter_script_en || 'Please paste a travel quote, rental rule, or UPI link to verify.',
          counter_script_hi: llmResult.counter_script_hi || 'Kripya kisi vendor ka rate, rental rule ya UPI link paste karein.',
          cyber_report_template: `No threat scan performed for non-travel input: "${raw}".`,
          citations: [],
          tariffs,
          engine: `${this.db.dialect === 'postgres' ? 'PGVector' : 'Vector'} Gemini RAG · Input Guard`,
        };
      }

      paymentRisk = Math.max(paymentRisk, Math.min(99, Math.round(Number(llmResult.breakdown?.payment ?? paymentRisk))));
      pricingRisk = Math.max(pricingRisk, Math.min(99, Math.round(Number(llmResult.breakdown?.pricing ?? pricingRisk))));
      identityRisk = Math.max(identityRisk, Math.min(99, Math.round(Number(llmResult.breakdown?.identity ?? identityRisk))));
      toutingRisk = Math.max(toutingRisk, Math.min(99, Math.round(Number(llmResult.breakdown?.touting ?? toutingRisk))));
    }

    const weightedScore = Math.round(
      Math.max(paymentRisk, pricingRisk, identityRisk, toutingRisk) * 0.62 +
        ((paymentRisk + pricingRisk + identityRisk + toutingRisk) / 4) * 0.38,
    );
    const llmScore =
      llmResult && typeof llmResult === 'object' && typeof llmResult.risk_score === 'number'
        ? Math.min(99, Math.max(0, Math.round(llmResult.risk_score)))
        : weightedScore;
    const riskScore = Math.max(12, Math.min(99, Math.max(weightedScore, llmScore)));

    const verdict: ThreatVerdict =
      riskScore >= 82
        ? 'CRITICAL SCAM ALERT'
        : riskScore >= 64
          ? 'HIGH SCAM RISK'
          : riskScore >= 40
            ? 'MODERATE CAUTION'
            : 'LOW RISK · VERIFY RECEIPT';

    const finalRedFlags =
      llmResult && typeof llmResult === 'object' && Array.isArray(llmResult.red_flags) && llmResult.red_flags.length > 0
        ? Array.from(new Set([...redFlags, ...llmResult.red_flags]))
        : redFlags;
    if (finalRedFlags.length === 0) {
      finalRedFlags.push('No known scam signatures triggered, still confirm official tariff board & GST receipt.');
    }

    const finalSafetyActions =
      llmResult && typeof llmResult === 'object' && Array.isArray(llmResult.safety_actions) && llmResult.safety_actions.length > 0
        ? Array.from(new Set([...safetyActions, ...llmResult.safety_actions]))
        : safetyActions;
    if (finalSafetyActions.length === 0) {
      finalSafetyActions.push('Record a quick 360° condition video for rentals and pay via verified counter/app.');
    }

    const counterScriptEn =
      (llmResult && typeof llmResult === 'object' && llmResult.counter_script_en?.trim()) ||
      (riskScore >= 65
        ? 'Counter-script: "I only book via the official counter / verified app with an itemized GST receipt, and I can only share Masked Aadhaar (no original ID handover)."'
        : 'Verification check: "Please show the official tariff card and confirm final price inclusive of taxes before proceeding."');

    const counterScriptHi =
      (llmResult && typeof llmResult === 'object' && llmResult.counter_script_hi?.trim()) ||
      (riskScore >= 65
        ? 'Hinglish reply: "Bhaiya main sirf official counter / app se GST bill ke saath book karta hoon, aur original Aadhaar nahi sirf Masked copy hi dunga."'
        : 'Hinglish check: "Bhaiya pehle official rate card dikha dijiye aur final bill tax ke saath confirm kar dijiye."');

    const cyberReportTemplate = [
      `TRAVORA SCAM / CYBER INCIDENT BRIEF (${destination})`,
      `Risk Score: ${riskScore}% (${verdict})`,
      quotedAmount ? `Quoted Amount: INR ${quotedAmount}` : null,
      upi.vpa ? `Suspicious UPI VPA: ${upi.vpa}${upi.payee ? ` (${upi.payee})` : ''}` : null,
      urlMatches.length > 0 ? `Suspicious Links: ${urlMatches.join(', ')}` : null,
      `Observed Text: "${raw}"`,
      `Key Flags: ${finalRedFlags.join(' | ')}`,
      `Helplines: 1930 (Cyber/UPI Fraud) · 1363 (Tourist Helpline) · 112 (Emergency)`,
    ]
      .filter(Boolean)
      .join('\n');

    const enginePrefix =
      llmResult && typeof llmResult === 'object'
        ? this.db.dialect === 'postgres'
          ? 'PGVector Gemini RAG + Tariff Engine'
          : 'Gemini Vector RAG + Tariff Engine'
        : this.db.dialect === 'postgres'
          ? 'PGVector Hybrid RAG + Tariff Engine'
          : 'SQLite Vector RAG + Tariff Engine';

    return {
      risk_score: riskScore,
      verdict,
      destination,
      is_relevant: true,
      breakdown: {
        payment: paymentRisk,
        pricing: pricingRisk,
        identity: identityRisk,
        touting: toutingRisk,
      },
      extracted_entities: {
        quoted_amount: quotedAmount,
        matched_item: matchedBenchmark?.item ?? null,
        fair_range: fairRange,
        overcharge_percent: overchargePercent,
        upi_vpa: upi.vpa,
        upi_payee: upi.payee,
        urls: urlMatches,
      },
      red_flags: finalRedFlags,
      safety_actions: finalSafetyActions,
      counter_script_en: counterScriptEn,
      counter_script_hi: counterScriptHi,
      cyber_report_template: cyberReportTemplate,
      citations,
      tariffs,
      engine: enginePrefix,
    };
  }

  async askGrounded(params: {
    query: string;
    destination?: string;
    type?: GuideType;
  }): Promise<RagGroundedAnswer> {
    const q = params.query.trim();
    const destination = params.destination?.trim() || 'India';
    const cityKey = resolveCityKey(destination);
    const tariffs = this.getTariffsForDestination(destination);

    if (isCasualNonTravelInput(q, TRAVEL_OR_THREAT_HINT_PATTERN.test(q))) {
      return {
        query: q,
        destination,
        confidence: 0,
        answer: `Please ask a specific travel, scam, permit, or fair-tariff question for ${destination} (for example: "scooter deposit rule" or "official darshan pass").`,
        citations: [],
        tariffs,
        source: 'Vector RAG · Input Guard',
      };
    }

    const minSim = this.useLiveAi ? 0.42 : 0.18;
    let citations = await this.search({
      query: q,
      destination: cityKey === 'default' ? undefined : destination,
      type: params.type,
      limit: 4,
      minSimilarity: minSim,
    });
    if (citations.length === 0) {
      citations = await this.search({
        query: q,
        type: params.type,
        limit: 4,
        minSimilarity: minSim,
      });
    }

    const topScore = citations[0]?.similarity_score ?? 0;
    const confidence = citations.length === 0 ? 0 : Math.round(Math.min(99, topScore * 100));

    if (this.useLiveAi && this.geminiApiKey) {
      const synthesized = await this.generateWithGemini<string>(
        [
          'You are Travora AI Grounded Travel Safety Assistant.',
          'Answer the user question concisely using ONLY the retrieved RAG documents and official city tariff benchmarks provided.',
          'Cite sources inline as [1], [2], [3] matching the provided list. If no retrieved document matches the question, clearly say no local verified guide matched and share only the official tariff/general safety rule without inventing facts.',
        ].join('\n'),
        JSON.stringify({
          query: q,
          destination,
          tariffs,
          citations: citations.slice(0, 4).map((c, idx) => ({
            ref: `[${idx + 1}]`,
            title: c.title,
            destination: c.destination,
            type: c.type,
            summary: c.summary,
            action_advice: c.action_advice,
            source_ref: c.source_ref,
            similarity_score: c.similarity_score,
          })),
        }),
        false,
      );

      if (typeof synthesized === 'string' && synthesized.trim().length > 0) {
        return {
          query: q,
          destination,
          confidence,
          answer: synthesized.trim(),
          citations,
          tariffs,
          source: this.db.dialect === 'postgres' ? 'PGVector Gemini RAG' : 'Gemini Vector RAG',
        };
      }
    }

    if (citations.length === 0) {
      return {
        query: q,
        destination,
        confidence: 0,
        answer: `No verified guide matched "${q}" for ${destination}. Standard rule: never surrender original ID, verify official tariff boards (${tariffs[0]?.authority ?? 'local counter'}), and insist on GST receipts.`,
        citations: [],
        tariffs,
        source: 'Vector RAG',
      };
    }

    const lines = citations.slice(0, 3).map((g, idx) => {
      return `[${idx + 1}] ${g.title} (${g.destination}): ${g.summary} → Action: ${g.action_advice}`;
    });

    return {
      query: q,
      destination,
      confidence,
      answer: lines.join('\n\n'),
      citations,
      tariffs,
      source: this.db.dialect === 'postgres' ? 'PGVector Hybrid RAG' : 'SQLite Vector RAG',
    };
  }
}
