import assert from 'node:assert/strict';
import test from 'node:test';
import { convertPlaceholdersToPg, openDatabaseClient } from '../src/db/client.ts';
import { initSchema } from '../src/db/schema.ts';
import { computeEmbedding, cosineSimilarity, EMBEDDING_DIM, RagService } from '../src/services/ragService.ts';

test('computeEmbedding produces normalized vectors with higher similarity for matching topics', () => {
  const qVec = computeEmbedding('Goa scooter rental deposit scam');
  const matchVec = computeEmbedding('Goa scooter rental scratch scam shield deposit');
  const unrelatedVec = computeEmbedding('Ladakh inner line permit postpaid sim');

  assert.equal(qVec.length, EMBEDDING_DIM);
  const simMatch = cosineSimilarity(qVec, matchVec);
  const simUnrelated = cosineSimilarity(qVec, unrelatedVec);
  assert.ok(simMatch > simUnrelated, `Expected ${simMatch} > ${simUnrelated}`);
});

test('RagService stores guides and filters by type and destination', async () => {
  const db = await openDatabaseClient({ dbPath: ':memory:' });
  await initSchema(db);
  try {
    const rag = new RagService(db);
    await rag.addGuide({
      id: 'g-1',
      destination: 'Ujjain',
      title: 'Mahakal Bhasma Aarti Official Pass',
      type: 'PERMIT_RULE',
      summary: 'Use official portal for Darshan.',
      action_advice: 'Avoid touts near corridor.',
      source_ref: 'rag/ujjain.md',
      tags: ['ujjain', 'mahakal', 'permit'],
    });
    await rag.addGuide({
      id: 'g-2',
      destination: 'Ujjain',
      title: 'Kaliadeh River Picnic',
      type: 'HIDDEN_GEM',
      summary: 'Calm river island.',
      action_advice: 'Carry snacks.',
      source_ref: 'rag/ujjain.md',
      tags: ['ujjain', 'picnic'],
    });

    const permits = await rag.search({ query: 'mahakal pass', destination: 'Ujjain', type: 'PERMIT_RULE' });
    assert.equal(permits.length, 1);
    assert.equal(permits[0].id, 'g-1');
  } finally {
    await db.close();
  }
});

test('convertPlaceholdersToPg converts ? placeholders while ignoring quoted literals', () => {
  const sql = "SELECT * FROM trips WHERE id = ? AND note = 'why?' AND days = ?";
  assert.equal(
    convertPlaceholdersToPg(sql),
    "SELECT * FROM trips WHERE id = $1 AND note = 'why?' AND days = $2",
  );
});

test('RagService analyzeThreat detects overcharge, ID demand, UPI risk, and cites matching RAG guides', async () => {
  const db = await openDatabaseClient({ dbPath: ':memory:' });
  await initSchema(db);
  try {
    const rag = new RagService(db);
    await rag.addGuide({
      id: 'g-goa-1',
      destination: 'Goa',
      title: 'Scooter Rental Scratch & Deposit Scam',
      type: 'SCAM_ALERT',
      summary: 'Vendors claim scratches and withhold deposit or original Aadhar.',
      action_advice: 'Take 360 video and share Masked Aadhaar only.',
      source_ref: 'rag/goa_scam_shield.md',
      tags: ['goa', 'scooter', 'aadhar', 'deposit'],
    });

    const result = await rag.analyzeThreat({
      text: 'Scooter ₹1500/day + leave original Aadhar card and pay ₹1000 advance to scootergoa@ybl',
      destination: 'Goa, India',
    });

    assert.ok(result.risk_score >= 80, `Expected high risk score, got ${result.risk_score}`);
    assert.equal(result.extracted_entities.quoted_amount, 1500);
    assert.equal(result.extracted_entities.upi_vpa, 'scootergoa@ybl');
    assert.ok((result.extracted_entities.overcharge_percent ?? 0) >= 150);
    assert.ok(result.breakdown.identity >= 80);
    assert.ok(result.citations.length >= 1);
    assert.equal(result.citations[0].id, 'g-goa-1');

    const grounded = await rag.askGrounded({
      query: 'scooter deposit aadhar',
      destination: 'Goa, India',
    });
    assert.ok(grounded.confidence >= 20);
    assert.ok(grounded.answer.includes('[1]'));
    assert.ok(grounded.tariffs.length >= 1);

    // Casual / irrelevant input guard ("kkrh")
    const casual = await rag.analyzeThreat({
      text: 'kkrh',
      destination: 'Goa, India',
    });
    assert.equal(casual.risk_score, 0);
    assert.equal(casual.is_relevant, false);
    assert.equal(casual.verdict, 'NO THREAT SIGNAL · ENTER QUOTE / MSG');
    assert.equal(casual.citations.length, 0);
  } finally {
    await db.close();
  }
});

test('RagService uses live Gemini 768-dim embeddings, similarity threshold, LLM synthesis, and backfill', async () => {
  const db = await openDatabaseClient({ dbPath: ':memory:' });
  await initSchema(db);
  try {
    // Seed a legacy 128-dim row to verify backfill upgrade
    await db.execute(
      `INSERT INTO rag_guides
       (id, destination, title, type, summary, action_advice, source_ref, tags_json, embedding_json, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        'legacy-1',
        'Goa',
        'Scooter Deposit Trap',
        'SCAM_ALERT',
        'Roadside bike rentals demand original Aadhaar and inflate scratch bills.',
        'Take 360 video and only share Masked Aadhaar.',
        'rag/goa.md',
        JSON.stringify(['goa', 'scooter', 'aadhaar']),
        JSON.stringify(new Array(128).fill(0.05)),
        new Date().toISOString(),
      ],
    );

    const mockFetch: typeof fetch = async (url, init) => {
      const urlStr = String(url);
      if (urlStr.includes(':embedContent')) {
        const body = JSON.parse(String(init?.body ?? '{}')) as { content?: { parts?: Array<{ text?: string }> } };
        const txt = (body.content?.parts?.[0]?.text ?? '').toLowerCase();
        const vec = new Array<number>(EMBEDDING_DIM).fill(0);
        if (txt.includes('scooter') || txt.includes('aadhaar') || txt.includes('deposit')) {
          vec[0] = 0.9;
          vec[1] = 0.4;
        } else {
          vec[500] = 1.0;
        }
        return new Response(JSON.stringify({ embedding: { values: vec } }), { status: 200 });
      }

      if (urlStr.includes(':generateContent')) {
        return new Response(
          JSON.stringify({
            candidates: [
              {
                content: {
                  parts: [
                    {
                      text: JSON.stringify({
                        is_relevant: true,
                        risk_score: 91,
                        breakdown: { payment: 80, pricing: 85, identity: 95, touting: 20 },
                        red_flags: ['Original Aadhaar retention + overpriced scooter rental detected by Gemini RAG.'],
                        safety_actions: ['Show Masked Aadhaar only and record 360-degree video.'],
                        counter_script_en: 'I only share Masked Aadhaar and pay at verified Goa Rental Union rates.',
                        counter_script_hi: 'Bhaiya main sirf Masked Aadhaar dunga aur union rate pe hi book karunga.',
                      }),
                    },
                  ],
                },
              },
            ],
          }),
          { status: 200 },
        );
      }

      return new Response('Not found', { status: 404 });
    };

    const rag = new RagService(db, {
      geminiApiKey: 'test-gemini-key',
      useLiveAi: true,
      fetchImpl: mockFetch,
    });

    const upgraded = await rag.backfillEmbeddings();
    assert.equal(upgraded, 1);

    const row = await db.queryOne<{ embedding_json: string }>('SELECT embedding_json FROM rag_guides WHERE id = ?', [
      'legacy-1',
    ]);
    assert.equal((JSON.parse(row!.embedding_json) as number[]).length, EMBEDDING_DIM);

    // Irrelevant semantic query should be filtered out by threshold
    const noisy = await rag.search({ query: 'quantum physics black hole', minSimilarity: 0.45 });
    assert.equal(noisy.length, 0);

    // Relevant threat triggers Gemini RAG + LLM synthesis
    const analysis = await rag.analyzeThreat({
      text: 'Scooter ₹1500/day + leave original Aadhaar',
      destination: 'Goa, India',
    });
    assert.equal(analysis.risk_score, 91);
    assert.equal(analysis.citations.length, 1);
    assert.equal(analysis.citations[0].id, 'legacy-1');
    assert.ok(analysis.engine.includes('Gemini'));
  } finally {
    await db.close();
  }
});
