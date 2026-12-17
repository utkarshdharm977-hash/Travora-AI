import crypto from 'node:crypto';
import { matchDestinationProfile } from '../data/seedCatalog.ts';
import type { DbClient } from '../db/client.ts';
import type {
  CallActiveChannel,
  CallPreferredChannel,
  CallPurpose,
  CallStatus,
  VoiceCallRecord,
  VoiceCallTurn,
} from '../types.ts';
import { calculateMinSettlement } from './settlementService.ts';
import type { TripService } from './tripService.ts';
import type { WeatherService } from './weatherService.ts';

export interface TwilioVoiceConfig {
  accountSid?: string;
  authToken?: string;
  fromNumber?: string;
  publicBaseUrl?: string;
  bolnaApiKey?: string;
  bolnaAgentId?: string;
  bolnaFromNumber?: string;
}

export interface TriggerVoiceCallInput {
  trip_id?: string | null;
  user_id?: string | null;
  user_name?: string;
  phone_number?: string;
  call_purpose?: CallPurpose;
  preferred_channel?: CallPreferredChannel;
  language?: string;
  custom_message?: string;
  context?: Record<string, unknown>;
}

interface VoiceCallRow extends Record<string, unknown> {
  id: string;
  trip_id: string | null;
  user_id: string | null;
  user_name: string;
  phone_number: string;
  call_purpose: CallPurpose;
  preferred_channel: CallPreferredChannel;
  active_channel: CallActiveChannel;
  status: CallStatus;
  fallback_triggered: number;
  fallback_reason: string | null;
  twilio_call_sid: string | null;
  language: string;
  context_json: string;
  transcript_json: string;
  conversation_log: string;
  recording_url: string | null;
  flagged_abuse: number;
  flagged_reason: string | null;
  outcome_summary: string | null;
  action_taken: string | null;
  created_at: string;
  updated_at: string;
}

export function formatConversationLog(turns: VoiceCallTurn[]): string {
  return turns
    .map((t) => `[${t.timestamp}] ${t.speaker.toUpperCase()}: ${t.text}`)
    .join('\n');
}

const ABUSE_PATTERN =
  /\b(fuck|fucking|bitch|bastard|asshole|shit|slut|whore|idiot|stupid|moron|kill you|threat|gaali|gali|madarchod|behenchod|bhosdike|chutiya|harami|kamina|kutta|saala|mc|bc)\b/i;

export function detectAbuseOrProfanity(text: string): { flagged: boolean; reason: string | null } {
  if (ABUSE_PATTERN.test(text)) {
    return { flagged: true, reason: 'ABUSIVE_OR_HARASSMENT_LANGUAGE_DETECTED' };
  }
  return { flagged: false, reason: null };
}

function escapeXml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
}

export function normalizeDialPhone(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return '';
  const hasPlus = trimmed.startsWith('+');
  const digits = trimmed.replace(/\D/g, '');
  if (digits.length === 10) return `+91${digits}`;
  if (digits.length === 12 && digits.startsWith('91')) return `+${digits}`;
  if (digits.length >= 8) return hasPlus ? `+${digits}` : `+${digits}`;
  return '';
}

function parseJsonSafe<T>(raw: string, fallback: T): T {
  try {
    return JSON.parse(raw) as T;
  } catch {
    return fallback;
  }
}

function mapRow(row: VoiceCallRow): VoiceCallRecord {
  const transcript = parseJsonSafe<VoiceCallTurn[]>(row.transcript_json, []);
  const conversationLog = row.conversation_log?.trim()
    ? row.conversation_log
    : formatConversationLog(transcript);

  return {
    id: row.id,
    trip_id: row.trip_id,
    user_id: row.user_id,
    user_name: row.user_name,
    phone_number: row.phone_number,
    call_purpose: row.call_purpose,
    preferred_channel: row.preferred_channel,
    active_channel: row.active_channel,
    status: row.status,
    fallback_triggered: Boolean(row.fallback_triggered),
    fallback_reason: row.fallback_reason,
    twilio_call_sid: row.twilio_call_sid,
    language: row.language,
    context: parseJsonSafe<Record<string, unknown>>(row.context_json, {}),
    transcript,
    conversation_log: conversationLog,
    recording_url: row.recording_url ?? null,
    flagged_abuse: Boolean(row.flagged_abuse),
    flagged_reason: row.flagged_reason ?? null,
    outcome_summary: row.outcome_summary,
    action_taken: row.action_taken,
    created_at: row.created_at,
    updated_at: row.updated_at,
  };
}

function classifyTwilioFailure(httpStatus: number, bodyText: string): string {
  const lower = bodyText.toLowerCase();
  if (httpStatus === 402 || lower.includes('insufficient') || lower.includes('balance')) {
    return 'SIM_BALANCE_OR_LIMIT_EXHAUSTED';
  }
  if (httpStatus === 429 || lower.includes('rate limit') || lower.includes('quota')) {
    return 'SIM_RATE_OR_TRIAL_LIMIT_REACHED';
  }
  if (lower.includes('21219') || lower.includes('unverified') || (lower.includes('trial') && lower.includes('verified'))) {
    return 'SIM_TRIAL_UNVERIFIED_NUMBER';
  }
  if (lower.includes('20003') || httpStatus === 401) {
    return 'SIM_AUTH_FAILED';
  }
  if (lower.includes('21211') || lower.includes('invalid')) {
    return 'SIM_INVALID_PHONE_NUMBER';
  }
  return `SIM_PROVIDER_ERROR_${httpStatus}`;
}

export class VoiceCallService {
  private readonly db: DbClient;
  private readonly tripService: TripService;
  private readonly weatherService: WeatherService;
  private readonly twilioConfig: TwilioVoiceConfig;
  private readonly fetchImpl: typeof fetch;

  constructor(
    db: DbClient,
    tripService: TripService,
    weatherService: WeatherService,
    twilioConfig: TwilioVoiceConfig = {},
    fetchImpl: typeof fetch = fetch,
  ) {
    this.db = db;
    this.tripService = tripService;
    this.weatherService = weatherService;
    this.twilioConfig = twilioConfig;
    this.fetchImpl = fetchImpl;
  }

  private getTwilioSettings() {
    const accountSid = (
      this.twilioConfig.accountSid ?? process.env.TWILIO_ACCOUNT_SID ?? ''
    ).trim();
    const authToken = (
      this.twilioConfig.authToken ?? process.env.TWILIO_AUTH_TOKEN ?? ''
    ).trim();
    const fromNumber = (
      this.twilioConfig.fromNumber ?? process.env.TWILIO_FROM_NUMBER ?? ''
    ).trim();
    const publicBaseUrl = (
      this.twilioConfig.publicBaseUrl ?? process.env.PUBLIC_BASE_URL ?? ''
    )
      .trim()
      .replace(/\/+$/, '');

    return { accountSid, authToken, fromNumber, publicBaseUrl };
  }

  private getBolnaSettings() {
    const apiKey = (
      this.twilioConfig.bolnaApiKey ?? process.env.BOLNA_API_KEY ?? ''
    ).trim();
    const agentId = (
      this.twilioConfig.bolnaAgentId ?? process.env.BOLNA_AGENT_ID ?? ''
    ).trim();
    const fromNumber = (
      this.twilioConfig.bolnaFromNumber ?? process.env.BOLNA_FROM_NUMBER ?? ''
    ).trim();
    return { apiKey, agentId, fromNumber };
  }

  getCapabilities() {
    const twilio = this.getTwilioSettings();
    const bolna = this.getBolnaSettings();
    const bolnaReady = Boolean(bolna.apiKey && bolna.agentId);
    const twilioReady = Boolean(
      twilio.accountSid &&
        twilio.authToken &&
        twilio.fromNumber &&
        twilio.publicBaseUrl,
    );
    const simReady = bolnaReady || twilioReady;
    const llmProvider = process.env.GEMINI_API_KEY?.trim()
      ? 'gemini'
      : process.env.GROQ_API_KEY?.trim()
        ? 'groq'
        : process.env.OPENAI_API_KEY?.trim()
          ? 'openai'
          : 'travora-smart-voice-fallback';

    return {
      sim_configured: simReady,
      sim_provider: bolnaReady ? 'bolna' : twilioReady ? 'twilio' : 'none',
      bolna_configured: bolnaReady,
      twilio_account_present: Boolean(twilio.accountSid && twilio.authToken),
      twilio_from_number_present: Boolean(twilio.fromNumber),
      public_webhook_url_present: Boolean(twilio.publicBaseUrl),
      internet_call_ready: true,
      auto_fallback_enabled: true,
      llm_provider: llmProvider,
    };
  }

  async triggerCall(input: TriggerVoiceCallInput): Promise<VoiceCallRecord> {
    const callId = `call-${crypto.randomUUID().slice(0, 10)}`;
    const now = new Date().toISOString();
    const purpose: CallPurpose = input.call_purpose ?? 'WEATHER_ALERT';
    const preferred: CallPreferredChannel =
      input.preferred_channel ?? 'HYBRID_SIM_FIRST';
    const language = input.language?.trim() || 'en-IN';
    const userName = (input.user_name ?? '').trim() || 'Traveler';
    const dialPhone = normalizeDialPhone(input.phone_number ?? '');

    const enrichedContext = await this.buildCallContext({
      tripId: input.trip_id ?? null,
      purpose,
      userName,
      customMessage: input.custom_message,
      extra: input.context ?? {},
    });

    const greeting = this.buildOpeningGreeting(purpose, userName, enrichedContext);
    const initialTranscript: VoiceCallTurn[] = [
      { speaker: 'ai', text: greeting, timestamp: now },
    ];

    let activeChannel: CallActiveChannel = 'SIM';
    let status: CallStatus = 'INITIATED';
    let fallbackTriggered = false;
    let fallbackReason: string | null = null;
    let twilioSid: string | null = null;

    if (preferred === 'INTERNET_ONLY') {
      activeChannel = 'INTERNET_CALL';
      status = 'RINGING_IN_APP';
    } else {
      const simAttempt = await this.attemptSimCall(
        callId,
        dialPhone,
        userName,
        purpose,
        greeting,
        enrichedContext,
        preferred === 'SIM_ONLY',
      );
      if (simAttempt.ok) {
        activeChannel = 'SIM';
        status = 'SIM_RINGING';
        twilioSid = simAttempt.callSid;
      } else if (preferred === 'SIM_ONLY') {
        activeChannel = 'SIM';
        status = 'FAILED';
        fallbackReason = simAttempt.reason;
      } else {
        // Hybrid SIM-first: automatically switch to free In-App Internet Call!
        activeChannel = 'INTERNET_CALL';
        status = 'RINGING_IN_APP';
        fallbackTriggered = true;
        fallbackReason = simAttempt.reason;
      }
    }

    await this.db.execute(
      `INSERT INTO voice_calls (
        id, trip_id, user_id, user_name, phone_number, call_purpose,
        preferred_channel, active_channel, status, fallback_triggered,
        fallback_reason, twilio_call_sid, language, context_json,
        transcript_json, conversation_log, recording_url, flagged_abuse, flagged_reason,
        outcome_summary, action_taken, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        callId,
        input.trip_id ?? null,
        input.user_id ?? null,
        userName,
        dialPhone,
        purpose,
        preferred,
        activeChannel,
        status,
        fallbackTriggered ? 1 : 0,
        fallbackReason,
        twilioSid,
        language,
        JSON.stringify(enrichedContext),
        JSON.stringify(initialTranscript),
        formatConversationLog(initialTranscript),
        null,
        0,
        null,
        null,
        null,
        now,
        now,
      ],
    );

    const created = await this.getCallById(callId);
    if (!created) {
      throw new Error('Failed to persist voice call record');
    }
    return created;
  }

  async triggerWelcomeCallIfFirstTime(params: {
    userId: string;
    userName: string;
    phoneNumber: string;
    force?: boolean;
  }): Promise<VoiceCallRecord | null> {
    if (!params.force) {
      const alreadySent = await this.db.queryOne<{ id: string }>(
        `SELECT id FROM voice_calls
         WHERE user_id = ? AND call_purpose = 'WELCOME_ONBOARDING'
         LIMIT 1`,
        [params.userId],
      );
      if (alreadySent) {
        return null;
      }
    }

    let latestTripId: string | null = null;
    try {
      const trips = await this.tripService.listTrips();
      const userTrip = trips.find((t) => t.created_by === params.userId);
      latestTripId = userTrip?.id ?? null;
    } catch {
      // Welcome call still works without an active trip.
    }

    return this.triggerCall({
      trip_id: latestTripId,
      user_id: params.userId,
      user_name: params.userName,
      phone_number: params.phoneNumber,
      call_purpose: 'WELCOME_ONBOARDING',
      preferred_channel: 'HYBRID_SIM_FIRST',
    });
  }

  private async attemptSimCall(
    callId: string,
    dialPhone: string,
    userName: string,
    purpose: CallPurpose,
    openingGreeting: string,
    context: Record<string, unknown>,
    strictSimOnly: boolean,
  ): Promise<{ ok: true; callSid: string } | { ok: false; reason: string }> {
    if (!dialPhone) {
      return { ok: false, reason: 'MISSING_OR_INVALID_PHONE_NUMBER' };
    }

    const bolna = this.getBolnaSettings();
    if (bolna.apiKey && bolna.agentId) {
      return this.attemptBolnaSimCall(
        callId,
        dialPhone,
        userName,
        purpose,
        openingGreeting,
        context,
        bolna,
      );
    }

    return this.attemptTwilioSimCall(callId, dialPhone, strictSimOnly);
  }

  private async attemptBolnaSimCall(
    callId: string,
    dialPhone: string,
    userName: string,
    purpose: CallPurpose,
    openingGreeting: string,
    context: Record<string, unknown>,
    bolna: { apiKey: string; agentId: string; fromNumber: string },
  ): Promise<{ ok: true; callSid: string } | { ok: false; reason: string }> {
    const hasDest = typeof context.destination === 'string' && context.destination.trim().length > 0;
    const destination = hasDest ? String(context.destination).trim() : 'Any destination';
    const customMsg =
      typeof context.custom_message === 'string' ? context.custom_message.trim() : '';

    let updateType = 'general_ai_assistant';
    let updateDetails = '';
    let nextSteps = 'Aap kisi bhi destination, hotel, budget, weather ya koi bhi sawal pooch sakte hain.';

    if (purpose === 'SAFE_CHECKIN') {
      updateType = 'safe_checkin';
      updateDetails = `${destination} trip ka night safe check-in pending hai`;
      nextSteps = 'Bas yeh confirm kar dein ki aap aur group safe hain, hum app mein check-in update kar denge';
    } else if (purpose === 'WELCOME_ONBOARDING') {
      updateType = 'welcome_onboarding';
      updateDetails =
        'Aapka Travora AI account ready hai. Aap kisi bhi destination, trip planning, hotel suggestions, weather shield ya koi bhi general sawal pooch sakte hain';
      nextSteps = 'Agar aapko trip plan, budget split, weather alert ya kisi bhi topic par query hai toh abhi pooch sakte hain';
    } else if (purpose === 'WEATHER_ALERT') {
      updateType = 'weather_plan_swap';
      updateDetails = String(
        context.advisory ??
          `${destination} mein weather alert ki wajah se outdoor plan ko indoor spot (${String(
            context.indoor_alternative ?? 'indoor alternative',
          )}) se swap kiya ja raha hai`,
      );
      nextSteps = `Aapka plan ${String(
        context.indoor_alternative ?? 'indoor alternative',
      )} par update ho jayega aur aapko naya schedule app par dikhega`;
    } else if (purpose === 'SETTLEMENT_REMINDER') {
      updateType = 'settlement_reminder';
      const transfers = Array.isArray(context.pending_transfers)
        ? (context.pending_transfers as Array<{ from?: string; to?: string; amount?: number }>)
        : [];
      if (transfers.length > 0) {
        const top = transfers[0];
        updateDetails = `${destination} trip ke group split mein ${top.from} ko ${top.to} ko ${Math.round(Number(top.amount ?? 0))} rupees settle karne hain`;
      } else {
        updateDetails = `${destination} trip ke group expenses aur UPI settlement summary ready hai`;
      }
      nextSteps = 'App ke Split & UPI tab se aap 1-tap UPI QR ke zariye settlement kar sakte hain';
    } else {
      updateType = 'general_ai_assistant';
      updateDetails =
        customMsg ||
        'User ne open-ended Travora AI voice assistant call start ki hai. Unke kisi bhi destination, travel, app ya general knowledge sawal ka seedha jawab dein.';
      nextSteps = 'Koi bhi sawal poochein, main turant help karungi.';
    }

    const payload: Record<string, unknown> = {
      agent_id: bolna.agentId,
      recipient_phone_number: dialPhone,
      user_data: {
        call_id: callId,
        user_name: userName,
        call_purpose: purpose,
        destination,
        opening_message: openingGreeting,
        update_type: updateType,
        update_details: updateDetails,
        resolution_time: 'lagbhag ek se do ghante',
        next_steps: nextSteps,
      },
    };
    if (bolna.fromNumber) {
      payload.from_phone_number = bolna.fromNumber;
    }

    try {
      const resp = await this.fetchImpl('https://api.bolna.ai/call', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${bolna.apiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(4500),
      });

      const bodyText = await resp.text();
      if (!resp.ok) {
        if (!process.env.NODE_TEST_CONTEXT) {
          console.warn(`[Bolna Voice] Call trigger failed (${resp.status}) for ${dialPhone}: ${bodyText.slice(0, 180)}`);
        }
        return {
          ok: false,
          reason: classifyTwilioFailure(resp.status, bodyText),
        };
      }

      const parsed = parseJsonSafe<{ execution_id?: string; id?: string }>(
        bodyText,
        {},
      );
      const execId = parsed.execution_id ?? parsed.id;
      if (!execId) {
        return { ok: false, reason: 'SIM_INVALID_PROVIDER_RESPONSE' };
      }
      return { ok: true, callSid: execId };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'network_error';
      return { ok: false, reason: `SIM_NETWORK_ERROR:${msg.slice(0, 60)}` };
    }
  }

  private async attemptTwilioSimCall(
    callId: string,
    dialPhone: string,
    _strictSimOnly: boolean,
  ): Promise<{ ok: true; callSid: string } | { ok: false; reason: string }> {
    if (!dialPhone) {
      return { ok: false, reason: 'MISSING_OR_INVALID_PHONE_NUMBER' };
    }

    const twilio = this.getTwilioSettings();
    if (!twilio.accountSid || !twilio.authToken || !twilio.fromNumber) {
      return { ok: false, reason: 'TWILIO_CREDENTIALS_NOT_CONFIGURED' };
    }
    if (!twilio.publicBaseUrl) {
      return { ok: false, reason: 'PUBLIC_BASE_URL_REQUIRED_FOR_SIM_WEBHOOK' };
    }

    const endpoint = `https://api.twilio.com/2010-04-01/Accounts/${encodeURIComponent(
      twilio.accountSid,
    )}/Calls.json`;
    const authHeader = Buffer.from(
      `${twilio.accountSid}:${twilio.authToken}`,
    ).toString('base64');

    const form = new URLSearchParams({
      To: dialPhone,
      From: twilio.fromNumber,
      Url: `${twilio.publicBaseUrl}/api/calls/twiml/${encodeURIComponent(callId)}`,
      StatusCallback: `${twilio.publicBaseUrl}/api/calls/twilio-status/${encodeURIComponent(
        callId,
      )}`,
      StatusCallbackEvent: 'initiated ringing answered completed',
      Record: 'true',
      RecordingChannels: 'dual',
      RecordingStatusCallback: `${twilio.publicBaseUrl}/api/calls/twilio-recording/${encodeURIComponent(
        callId,
      )}`,
      RecordingStatusCallbackEvent: 'completed',
      Timeout: '25',
    });

    try {
      const resp = await this.fetchImpl(endpoint, {
        method: 'POST',
        headers: {
          Authorization: `Basic ${authHeader}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: form.toString(),
      });

      const bodyText = await resp.text();
      if (!resp.ok) {
        if (!process.env.NODE_TEST_CONTEXT) {
          console.warn(`[Bolna Voice] Call trigger failed (${resp.status}) for ${dialPhone}: ${bodyText.slice(0, 180)}`);
        }
        return {
          ok: false,
          reason: classifyTwilioFailure(resp.status, bodyText),
        };
      }

      const parsed = parseJsonSafe<{ sid?: string }>(bodyText, {});
      if (!parsed.sid) {
        return { ok: false, reason: 'SIM_INVALID_PROVIDER_RESPONSE' };
      }
      return { ok: true, callSid: parsed.sid };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'network_error';
      return { ok: false, reason: `SIM_NETWORK_ERROR:${msg.slice(0, 60)}` };
    }
  }

  private async buildCallContext(params: {
    tripId: string | null;
    purpose: CallPurpose;
    userName: string;
    customMessage?: string;
    extra: Record<string, unknown>;
  }): Promise<Record<string, unknown>> {
    const context: Record<string, unknown> = {
      ...params.extra,
      ...(params.customMessage ? { custom_message: params.customMessage } : {}),
    };

    if (!params.tripId) {
      return context;
    }

    const trip = await this.tripService.getTripById(params.tripId);
    if (!trip) return context;

    context.destination = trip.destination;
    context.weather_status = trip.weather_status;
    context.weather_risk_score = trip.weather_risk_score;
    context.is_disruption_active = trip.is_disruption_active;

    const outdoorSpots = (trip.activities ?? [])
      .filter((a) => a.is_outdoor && !a.is_swapped_for_weather)
      .map((a) => a.title);
    context.outdoor_activities = outdoorSpots.slice(0, 3);

    if (params.purpose === 'WEATHER_ALERT' && !context.indoor_alternative) {
      try {
        const adv = await this.weatherService.probeAdvisory({
          destination: trip.destination,
          weather_condition: 'AUTO',
        });
        context.indoor_alternative = adv.indoor_alternative;
        context.advisory = adv.advisory;
      } catch {
        // Keep call resilient even if live weather probe fails.
      }
    }

    if (params.purpose === 'SETTLEMENT_REMINDER') {
      const expenses = trip.expenses ?? [];
      const summary = calculateMinSettlement(
        trip.id,
        trip.members,
        expenses,
      );
      context.pending_transfers = summary.transfers.slice(0, 4);
      context.total_spent = summary.total_spent;
    }

    return context;
  }

  private buildOpeningGreeting(
    purpose: CallPurpose,
    userName: string,
    context: Record<string, unknown>,
  ): string {
    const destination = String(context.destination ?? 'your trip');
    const customMsg =
      typeof context.custom_message === 'string'
        ? context.custom_message.trim()
        : '';

    if (customMsg) {
      return `Hi ${userName}, Travora AI bol raha hoon. ${customMsg} Kya aap ispar kuch update chahte hain?`;
    }

    switch (purpose) {
      case 'WELCOME_ONBOARDING':
        return `Namaste ${userName}, Travora AI mein welcome! Main Ananya hoon. Aap mujhse kisi bhi destination, trip planning, hotels, weather ya koi bhi sawal pooch sakte hain — bataiye kya help chahiye?`;
      case 'WEATHER_ALERT': {
        const firstOutdoor =
          Array.isArray(context.outdoor_activities) &&
          context.outdoor_activities.length > 0
            ? String(context.outdoor_activities[0])
            : 'outdoor plan';
        const indoorAlt = String(
          context.indoor_alternative ?? 'curated indoor spot',
        );
        return `Namaste ${userName}, main Travora AI bol raha hoon. ${destination} mein weather risk alert hai jisse aapka ${firstOutdoor} affect ho sakta hai. Kya main isko ${indoorAlt} se swap kar doon?`;
      }
      case 'SAFE_CHECKIN':
        return `Hi ${userName}, Travora Safe Check-In call hai. Aapka ${destination} trip ka night check-in pending tha. Kya aap aur aapka group bilkul safe hain?`;
      case 'SETTLEMENT_REMINDER': {
        const transfers = Array.isArray(context.pending_transfers)
          ? (context.pending_transfers as Array<{
              from?: string;
              to?: string;
              amount?: number;
            }>)
          : [];
        if (transfers.length > 0) {
          const top = transfers[0];
          return `Hi ${userName}, Travora AI se bol raha hoon. ${destination} trip ke group split mein ${top.from} ko ${top.to} ko ${Math.round(Number(top.amount ?? 0))} rupees settle karne hain. Kya main UPI summary bhej doon?`;
        }
        return `Hi ${userName}, Travora AI se bol raha hoon. ${destination} trip ke saare expenses settled lag rahe hain. Koi naya expense add karna hai kya?`;
      }
      default:
        return `Namaste ${userName}, main Ananya hoon Travora AI se. Aap mujhse kisi bhi destination, travel plan, hotel, weather ya koi bhi general sawal pooch sakte hain — bataiye main aapki kya help karun?`;
    }
  }

  async getCallById(callId: string): Promise<VoiceCallRecord | null> {
    const row = await this.db.queryOne<VoiceCallRow>(
      'SELECT * FROM voice_calls WHERE id = ?',
      [callId],
    );
    return row ? mapRow(row) : null;
  }

  async listCalls(limit = 25): Promise<VoiceCallRecord[]> {
    const safeLimit = Math.max(1, Math.min(limit, 100));
    const rows = await this.db.query<VoiceCallRow>(
      'SELECT * FROM voice_calls ORDER BY created_at DESC LIMIT ?',
      [safeLimit],
    );
    return rows.map(mapRow);
  }

  async getPendingInAppCalls(userId?: string): Promise<VoiceCallRecord[]> {
    if (userId) {
      const candidateIds = new Set<string>([userId]);
      const matchedUser = await this.db.queryOne<{ id: string; email: string }>(
        'SELECT id, email FROM user_registrations WHERE id = ? OR LOWER(email) = LOWER(?) LIMIT 1',
        [userId, userId],
      );
      if (matchedUser) {
        candidateIds.add(matchedUser.id);
        candidateIds.add(matchedUser.email);
      }
      const ids = Array.from(candidateIds);
      const placeholders = ids.map(() => '?').join(', ');
      const rows = await this.db.query<VoiceCallRow>(
        `SELECT * FROM voice_calls
         WHERE active_channel = 'INTERNET_CALL'
           AND status = 'RINGING_IN_APP'
           AND (user_id IS NULL OR user_id = '' OR user_id IN (${placeholders}))
         ORDER BY created_at DESC LIMIT 5`,
        ids,
      );
      return rows.map(mapRow);
    }

    const rows = await this.db.query<VoiceCallRow>(
      `SELECT * FROM voice_calls
       WHERE active_channel = 'INTERNET_CALL' AND status = 'RINGING_IN_APP'
       ORDER BY created_at DESC LIMIT 5`,
    );
    return rows.map(mapRow);
  }

  async acceptInAppCall(callId: string): Promise<VoiceCallRecord | null> {
    const existing = await this.getCallById(callId);
    if (!existing) return null;
    const now = new Date().toISOString();
    await this.db.execute(
      `UPDATE voice_calls
       SET active_channel = 'INTERNET_CALL', status = 'IN_PROGRESS_IN_APP', updated_at = ?
       WHERE id = ?`,
      [now, callId],
    );
    return this.getCallById(callId);
  }

  async declineInAppCall(callId: string): Promise<VoiceCallRecord | null> {
    const existing = await this.getCallById(callId);
    if (!existing) return null;
    const now = new Date().toISOString();
    await this.db.execute(
      `UPDATE voice_calls
       SET status = 'DECLINED', outcome_summary = 'User declined in-app internet call', updated_at = ?
       WHERE id = ?`,
      [now, callId],
    );
    return this.getCallById(callId);
  }

  async hangupCall(callId: string, summary?: string): Promise<VoiceCallRecord | null> {
    const existing = await this.getCallById(callId);
    if (!existing) return null;
    const now = new Date().toISOString();
    await this.db.execute(
      `UPDATE voice_calls
       SET status = 'COMPLETED',
           outcome_summary = COALESCE(?, outcome_summary, 'Call completed'),
           updated_at = ?
       WHERE id = ?`,
      [summary ?? null, now, callId],
    );
    return this.getCallById(callId);
  }

  async handleTwilioStatus(
    callId: string,
    callStatusRaw: string,
    errorCode?: string,
  ): Promise<VoiceCallRecord | null> {
    const existing = await this.getCallById(callId);
    if (!existing) return null;

    const callStatus = callStatusRaw.trim().toLowerCase();
    const now = new Date().toISOString();

    if (callStatus === 'in-progress' || callStatus === 'answered') {
      await this.db.execute(
        `UPDATE voice_calls SET status = 'SIM_IN_PROGRESS', updated_at = ? WHERE id = ?`,
        [now, callId],
      );
      return this.getCallById(callId);
    }

    if (callStatus === 'completed') {
      // Only mark completed if we hadn't already switched to internet fallback.
      if (existing.active_channel === 'SIM') {
        await this.db.execute(
          `UPDATE voice_calls
           SET status = 'COMPLETED',
               outcome_summary = COALESCE(outcome_summary, 'SIM call completed'),
               updated_at = ?
           WHERE id = ?`,
          [now, callId],
        );
      }
      return this.getCallById(callId);
    }

    const isSimFailure = ['failed', 'busy', 'no-answer', 'canceled'].includes(
      callStatus,
    );
    if (isSimFailure) {
      const reason = `SIM_${callStatus.toUpperCase().replaceAll('-', '_')}${
        errorCode ? `_${errorCode}` : ''
      }`;
      if (existing.preferred_channel === 'SIM_ONLY') {
        await this.db.execute(
          `UPDATE voice_calls
           SET status = 'FAILED', fallback_reason = ?, outcome_summary = ?, updated_at = ?
           WHERE id = ?`,
          [reason, `SIM call ended: ${reason}`, now, callId],
        );
      } else {
        // Automatic fallback to In-App Internet Call!
        await this.db.execute(
          `UPDATE voice_calls
           SET active_channel = 'INTERNET_CALL',
               status = 'RINGING_IN_APP',
               fallback_triggered = 1,
               fallback_reason = ?,
               updated_at = ?
           WHERE id = ?`,
          [reason, now, callId],
        );
      }
    }

    return this.getCallById(callId);
  }

  async saveCallRecording(
    callId: string,
    recordingUrl: string,
    summary?: string,
  ): Promise<VoiceCallRecord | null> {
    const existing = await this.getCallById(callId);
    if (!existing) return null;
    const now = new Date().toISOString();
    await this.db.execute(
      `UPDATE voice_calls
       SET recording_url = ?,
           outcome_summary = COALESCE(?, outcome_summary),
           updated_at = ?
       WHERE id = ?`,
      [recordingUrl.trim(), summary ?? null, now, callId],
    );
    return this.getCallById(callId);
  }

  async handleBolnaWebhook(payload: Record<string, unknown>): Promise<VoiceCallRecord | null> {
    const executionId = String(
      payload.id ?? payload.execution_id ?? '',
    ).trim();
    const userData =
      payload.user_data && typeof payload.user_data === 'object'
        ? (payload.user_data as Record<string, unknown>)
        : {};
    const callIdFromData = String(userData.call_id ?? '').trim();

    let call: VoiceCallRecord | null = null;
    if (callIdFromData) {
      call = await this.getCallById(callIdFromData);
    }
    if (!call && executionId) {
      const row = await this.db.queryOne<VoiceCallRow>(
        'SELECT * FROM voice_calls WHERE twilio_call_sid = ? LIMIT 1',
        [executionId],
      );
      call = row ? mapRow(row) : null;
    }
    if (!call) return null;

    // Extract recording_url and transcript from Bolna execution webhook payload if provided.
    const telephonyData =
      payload.telephony_data && typeof payload.telephony_data === 'object'
        ? (payload.telephony_data as Record<string, unknown>)
        : {};
    const rawRecording = String(
      payload.recording_url ?? telephonyData.recording_url ?? '',
    ).trim();

    const now = new Date().toISOString();
    let updatedTranscript = [...call.transcript];
    let updatedConversationLog = call.conversation_log;
    let flaggedAbuse = call.flagged_abuse;
    let flaggedReason = call.flagged_reason;

    if (typeof payload.transcript === 'string' && payload.transcript.trim()) {
      const lines = payload.transcript
        .split(/\r?\n/)
        .map((l) => l.trim())
        .filter(Boolean);
      const parsedTurns: VoiceCallTurn[] = lines.map((line) => {
        const isUser = /^(user|caller|human)\s*:/i.test(line);
        const cleanText = line.replace(/^(user|caller|human|ai|assistant|agent|bot)\s*:\s*/i, '');
        return {
          speaker: isUser ? 'user' : 'ai',
          text: cleanText,
          timestamp: now,
        };
      });
      if (parsedTurns.length > 0) {
        updatedTranscript = parsedTurns;
        updatedConversationLog = formatConversationLog(parsedTurns);
      } else {
        updatedConversationLog = payload.transcript.trim();
      }
    } else if (Array.isArray(payload.transcript)) {
      const parsedTurns: VoiceCallTurn[] = [];
      for (const entry of payload.transcript) {
        if (!entry || typeof entry !== 'object') continue;
        const rec = entry as Record<string, unknown>;
        const role = String(rec.role ?? rec.speaker ?? 'ai').toLowerCase();
        const text = String(rec.content ?? rec.text ?? '').trim();
        if (!text) continue;
        parsedTurns.push({
          speaker: role.includes('user') || role.includes('human') ? 'user' : 'ai',
          text,
          timestamp: String(rec.timestamp ?? now),
        });
      }
      if (parsedTurns.length > 0) {
        updatedTranscript = parsedTurns;
        updatedConversationLog = formatConversationLog(parsedTurns);
      }
    }

    const userSpeechCombined = updatedTranscript
      .filter((t) => t.speaker === 'user')
      .map((t) => t.text)
      .join(' ');
    const abuseCheck = detectAbuseOrProfanity(userSpeechCombined || updatedConversationLog);
    if (abuseCheck.flagged) {
      flaggedAbuse = true;
      flaggedReason = abuseCheck.reason;
    }

    if (
      rawRecording ||
      updatedConversationLog !== call.conversation_log ||
      flaggedAbuse !== call.flagged_abuse
    ) {
      await this.db.execute(
        `UPDATE voice_calls
         SET transcript_json = ?,
             conversation_log = ?,
             recording_url = COALESCE(?, recording_url),
             flagged_abuse = ?,
             flagged_reason = COALESCE(?, flagged_reason),
             updated_at = ?
         WHERE id = ?`,
        [
          JSON.stringify(updatedTranscript),
          updatedConversationLog,
          rawRecording || null,
          flaggedAbuse ? 1 : 0,
          flaggedReason,
          now,
          call.id,
        ],
      );
    }

    const rawStatus = String(payload.status ?? '').trim().toLowerCase();
    const mapped =
      rawStatus === 'error' || rawStatus === 'stopped' || rawStatus === 'call-disconnected'
        ? 'failed'
        : rawStatus;

    return this.handleTwilioStatus(call.id, mapped);
  }

  async buildTwimlForCall(callId: string, speechResult?: string): Promise<string> {
    const call = await this.getCallById(callId);
    if (!call) {
      return '<?xml version="1.0" encoding="UTF-8"?><Response><Say>Call session not found.</Say><Hangup/></Response>';
    }

    const twilio = this.getTwilioSettings();
    const actionUrl = twilio.publicBaseUrl
      ? `${twilio.publicBaseUrl}/api/calls/twiml/${encodeURIComponent(callId)}`
      : `/api/calls/twiml/${encodeURIComponent(callId)}`;
    const gatherLang = call.language === 'hi-IN' ? 'hi-IN' : 'en-IN';
    const voiceName = 'Polly.Aditi';

    if (!speechResult || !speechResult.trim()) {
      const opening =
        call.transcript[0]?.text ??
        `Namaste ${call.user_name}, Travora AI voice assistant bol raha hoon.`;
      return [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<Response>',
        `  <Gather input="speech" language="${escapeXml(gatherLang)}" speechTimeout="auto" action="${escapeXml(actionUrl)}" method="POST">`,
        `    <Say voice="${voiceName}">${escapeXml(opening)}</Say>`,
        '  </Gather>',
        `  <Say voice="${voiceName}">Aapka response clear nahi mila, main aapko Travora app internet call par alert bhej raha hoon. Dhanyavaad.</Say>`,
        '  <Hangup/>',
        '</Response>',
      ].join('\n');
    }

    const turnResult = await this.processConversationTurn(callId, speechResult);
    if (turnResult.should_hangup) {
      return [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<Response>',
        `  <Say voice="${voiceName}">${escapeXml(turnResult.reply)}</Say>`,
        '  <Hangup/>',
        '</Response>',
      ].join('\n');
    }

    return [
      '<?xml version="1.0" encoding="UTF-8"?>',
      '<Response>',
      `  <Gather input="speech" language="${escapeXml(gatherLang)}" speechTimeout="auto" action="${escapeXml(actionUrl)}" method="POST">`,
      `    <Say voice="${voiceName}">${escapeXml(turnResult.reply)}</Say>`,
      '  </Gather>',
      `  <Say voice="${voiceName}">Thank you, have a safe trip!</Say>`,
      '  <Hangup/>',
      '</Response>',
    ].join('\n');
  }

  async processConversationTurn(
    callId: string,
    userMessage: string,
  ): Promise<{
    call: VoiceCallRecord;
    reply: string;
    should_hangup: boolean;
    action_taken: string | null;
  }> {
    const existing = await this.getCallById(callId);
    if (!existing) {
      throw new Error('VOICE_CALL_NOT_FOUND');
    }

    const cleanUserText = userMessage.trim();
    const now = new Date().toISOString();
    const nextTranscript: VoiceCallTurn[] = [
      ...existing.transcript,
      { speaker: 'user', text: cleanUserText, timestamp: now },
    ];

    const aiDecision = await this.generateAiReplyAndIntent(
      existing,
      nextTranscript,
      cleanUserText,
    );

    let actionTaken = existing.action_taken;
    let outcomeSummary = existing.outcome_summary;

    if (aiDecision.intent === 'APPROVE_WEATHER_REPLAN' && existing.trip_id) {
      try {
        const replan = await this.tripService.replanForWeather(existing.trip_id, {
          weather_condition: 'HEAVY_RAIN',
        });
        actionTaken = `WEATHER_REPLANNED (${replan.swapped_activities.length} swapped)`;
        outcomeSummary = `User approved weather swap; ${replan.swapped_activities.length} outdoor activities moved indoors.`;
      } catch {
        actionTaken = 'WEATHER_REPLAN_REQUESTED';
      }
    } else if (aiDecision.intent === 'CONFIRM_SAFE') {
      actionTaken = 'SAFE_CHECKIN_CONFIRMED';
      outcomeSummary = `${existing.user_name} confirmed safe via AI voice call.`;
      await this.tripService.recordN8nAlert({
        trip_id: existing.trip_id,
        event_type: 'SAFE_CHECKIN_CONFIRMED',
        destination: String(existing.context.destination ?? ''),
        risk_level: 'INFO',
        payload: { call_id: callId, user_message: cleanUserText },
        status: 'SAFE_CONFIRMED',
      });
    } else if (aiDecision.intent === 'TRIGGER_SOS') {
      actionTaken = 'SOS_ESCALATED';
      outcomeSummary = `Emergency reported during call: "${cleanUserText}"`;
      await this.tripService.recordN8nAlert({
        trip_id: existing.trip_id,
        event_type: 'SAFE_CHECKIN_SOS',
        destination: String(existing.context.destination ?? ''),
        risk_level: 'CRITICAL',
        payload: { call_id: callId, urgent_message: cleanUserText },
        status: 'SOS_TRIGGERED',
      });
    } else if (aiDecision.shouldHangup && !outcomeSummary) {
      outcomeSummary = 'Call wrapped up smoothly.';
    }

    const replyTimestamp = new Date().toISOString();
    nextTranscript.push({
      speaker: 'ai',
      text: aiDecision.reply,
      timestamp: replyTimestamp,
    });

    const nextStatus: CallStatus = aiDecision.shouldHangup
      ? 'COMPLETED'
      : existing.active_channel === 'SIM'
        ? 'SIM_IN_PROGRESS'
        : 'IN_PROGRESS_IN_APP';

    const abuseCheck = detectAbuseOrProfanity(cleanUserText);
    const flaggedAbuse = existing.flagged_abuse || abuseCheck.flagged;
    const flaggedReason = existing.flagged_reason ?? abuseCheck.reason;
    const conversationLog = formatConversationLog(nextTranscript);

    await this.db.execute(
      `UPDATE voice_calls
       SET transcript_json = ?,
           conversation_log = ?,
           flagged_abuse = ?,
           flagged_reason = ?,
           status = ?,
           action_taken = ?,
           outcome_summary = ?,
           updated_at = ?
       WHERE id = ?`,
      [
        JSON.stringify(nextTranscript),
        conversationLog,
        flaggedAbuse ? 1 : 0,
        flaggedReason,
        nextStatus,
        actionTaken,
        outcomeSummary,
        replyTimestamp,
        callId,
      ],
    );

    const updated = await this.getCallById(callId);
    if (!updated) {
      throw new Error('VOICE_CALL_UPDATE_FAILED');
    }

    return {
      call: updated,
      reply: aiDecision.reply,
      should_hangup: aiDecision.shouldHangup,
      action_taken: actionTaken,
    };
  }

  private async generateAiReplyAndIntent(
    call: VoiceCallRecord,
    transcript: VoiceCallTurn[],
    latestUserText: string,
  ): Promise<{ reply: string; intent: string; shouldHangup: boolean }> {
    const lower = latestUserText.toLowerCase().trim();
    const isEmergency = /\b(help|emergency|sos|danger|bachao|accident|lost|problem)\b/i.test(
      lower,
    );
    const hasQuestion =
      lower.includes('?') ||
      /\b(what|why|how|where|when|who|which|kya|kaise|kahan|kaun|kab|kitna|batao|bata|explain|tell me|suggest|recommend|chahiye|weather|mausam|forecast)\b/i.test(
        lower,
      );
    const isYes =
      !hasQuestion &&
      /\b(yes|yeah|haan|ha|han|ok|okay|sure|kardo|kar do|swap|confirm|thik|theek|safe)\b/i.test(
        lower,
      );
    const isBye =
      /^(?:ok\s+|okay\s+|alright\s+|theek hai\s+|fine\s+)?(?:bye|goodbye|bas|thank you|thanks|shukriya|dhanyavaad|cut|no|nahi|nai|nope|no thanks|nahi chahiye|nothing else)[!.,\s]*$/i.test(
        lower,
      ) || /\b(bye|goodbye|hang up|hangup|end call)\b/i.test(lower);

    const llmDecision = await this.tryExternalVoiceLlm(
      call,
      transcript,
      latestUserText,
    );
    if (llmDecision) {
      return llmDecision;
    }

    if (isEmergency) {
      return {
        reply:
          'Main turant high-priority SOS alert aapke group organizer aur emergency contacts ko bhej raha hoon. Safe jagah par rahiye!',
        intent: 'TRIGGER_SOS',
        shouldHangup: false,
      };
    }

    if (call.call_purpose === 'WEATHER_ALERT' && isYes && !call.action_taken) {
      const indoor = String(
        call.context.indoor_alternative ?? 'indoor alternative',
      );
      return {
        reply: `Done! Maine aapka outdoor plan ${indoor} se swap kar diya hai aur app mein update kar diya hai. Aur kuch help chahiye?`,
        intent: 'APPROVE_WEATHER_REPLAN',
        shouldHangup: false,
      };
    }

    if (call.call_purpose === 'SAFE_CHECKIN' && isYes && !call.action_taken) {
      return {
        reply:
          'Bahut badhiya! Maine aapka Safe Check-In confirm mark kar diya hai. Aapki trip shubh rahe, bye!',
        intent: 'CONFIRM_SAFE',
        shouldHangup: true,
      };
    }

    if (isBye) {
      return {
        reply:
          'Theek hai, Travora AI aapki help ke liye hamesha ready hai. Safe travels, bye!',
        intent: 'NONE',
        shouldHangup: true,
      };
    }

    if (/\b(split|upi|expense|paisa|paise|hisab|settle)\b/i.test(lower)) {
      return {
        reply:
          'Split & UPI tab mein aap bas natural line likh kar expense add kar sakte hain aur Minimum-Cashflow algorithm sabse kam UPI transfers nikal deta hai. Aur kuch poochhna hai?',
        intent: 'NONE',
        shouldHangup: false,
      };
    }

    if (/\b(weather|rain|storm|baarish|barish|mausam|replan|forecast|temp|temperature)\b/i.test(lower)) {
      const matchedDest = matchDestinationProfile(latestUserText);
      const targetDest =
        matchedDest?.canonical_name ?? String(call.context.destination ?? '').trim();
      if (targetDest) {
        try {
          const adv = await this.weatherService.probeAdvisory({
            destination: targetDest,
            weather_condition: 'AUTO',
          });
          return {
            reply: `${adv.destination} ka weather abhi ${adv.condition} aur ${adv.temperature_c} degree Celsius hai. ${adv.advisory} Aur kuch jaanna hai?`,
            intent: 'NONE',
            shouldHangup: false,
          };
        } catch {
          // Continue to standard weather fallback.
        }
      }
      return {
        reply:
          'Travora Storm Shield live weather check karke barish wale outdoor plans ko indoor spots se automatically swap kar deta hai. Kya aap kisi specific city ka mausam jaanna chahte hain?',
        intent: 'NONE',
        shouldHangup: false,
      };
    }

    if (/\b(scam|fraud|safety|permit|guide|rag|ticket|pnr)\b/i.test(lower)) {
      return {
        reply:
          'Scam RAG tab mein verified local scam warnings aur permit rules milte hain, aur Bookings tab mein QR scan se tickets save hote hain. Koi aur query hai?',
        intent: 'NONE',
        shouldHangup: false,
      };
    }

    const matchedCity = matchDestinationProfile(latestUserText);
    if (matchedCity) {
      const topSpots = matchedCity.spots.slice(0, 2).map((s) => s.title).join(' aur ');
      return {
        reply: `${matchedCity.canonical_name} ek shaandar choice hai! Wahan ${topSpots} zaroor explore karein aur stay ke liye ${matchedCity.stay_name} area accha hai. Is trip ka budget ya itinerary bataun?`,
        intent: 'NONE',
        shouldHangup: false,
      };
    }

    const webAnswer = await this.tryGeneralKnowledgeVoiceFallback(latestUserText);
    if (webAnswer) {
      return {
        reply: webAnswer,
        intent: 'NONE',
        shouldHangup: false,
      };
    }

    return {
      reply:
        'Main aapki har travel destination, hotel suggestion, weather, UPI split ya kisi bhi general sawal mein help kar sakti hoon. Bataiye kis cheez ke baare mein jaanna hai?',
      intent: 'NONE',
      shouldHangup: false,
    };
  }

  private async tryGeneralKnowledgeVoiceFallback(query: string): Promise<string | null> {
    if (process.env.NODE_TEST_CONTEXT && this.fetchImpl === fetch) {
      return null;
    }

    const topic = query
      .trim()
      .replace(/[?!.]+$/, '')
      .replace(
        /^(?:please\s+|can you\s+|tell me\s+|explain\s+|what is the\s+|what is\s+|who is the\s+|who is\s+|where is\s+|when was\s+|why is\s+|how does\s+|define\s+)/i,
        '',
      )
      .replace(/\b(kya hai|kya hota hai|kaun hai|kahan hai|batao|samjhao|mujhe|jana hai|jaana hai)\b/gi, '')
      .replace(/\s+/g, ' ')
      .trim();

    if (!topic) return null;

    try {
      const searchUrl = `https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(
        topic,
      )}&srlimit=1&format=json`;
      const searchResp = await this.fetchImpl(searchUrl, {
        headers: { 'User-Agent': 'TravoraAI/1.0 (support@travora.ai)' },
        signal: AbortSignal.timeout(3500),
      });
      if (!searchResp.ok) return null;
      const searchJson = (await searchResp.json()) as {
        query?: { search?: Array<{ title?: string }> };
      };
      const title = searchJson.query?.search?.[0]?.title;
      if (!title) return null;

      const sumResp = await this.fetchImpl(
        `https://en.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(
          title.replace(/ /g, '_'),
        )}`,
        {
          headers: { 'User-Agent': 'TravoraAI/1.0 (support@travora.ai)' },
          signal: AbortSignal.timeout(3500),
        },
      );
      if (!sumResp.ok) return null;
      const sumJson = (await sumResp.json()) as { extract?: string };
      const extract = (sumJson.extract ?? '').replace(/\s+/g, ' ').trim();
      if (!extract) return null;

      const sentences = extract.split(/(?<=[.!?])\s+/).slice(0, 2).join(' ');
      const clean = sentences.length > 260 ? `${sentences.slice(0, 250)}...` : sentences;
      return `${clean} Aur kuch poochhna hai?`;
    } catch {
      return null;
    }
  }

  private async tryExternalVoiceLlm(
    call: VoiceCallRecord,
    transcript: VoiceCallTurn[],
    latestUserText: string,
  ): Promise<{ reply: string; intent: string; shouldHangup: boolean } | null> {
    const geminiKey = process.env.GEMINI_API_KEY?.trim() ?? '';
    const groqKey = process.env.GROQ_API_KEY?.trim() ?? '';
    const openAiKey = process.env.OPENAI_API_KEY?.trim() ?? '';

    if (!geminiKey && !groqKey && !openAiKey) {
      return null;
    }

    const historyText = transcript
      .slice(-8)
      .map((t) => `${t.speaker.toUpperCase()}: ${t.text}`)
      .join('\n');

    const systemPrompt = [
      'You are Ananya, Travora AI Universal Voice Assistant on a live voice call.',
      'Answer ANY question the user asks clearly, accurately, and helpfully: ANY travel destination worldwide (Thailand, Bali, Goa, Manali, Ujjain, Dubai, Europe, etc.), hotel and budget guidance, itinerary planning, weather, Travora AI app features (Storm Shield, Split & UPI, Ticket Vault, Scam RAG, Safe Check-In SOS), AND any general-knowledge question (science, tech, history, math, daily life, etc.).',
      'Do NOT restrict the conversation to the active trip destination if the user asks about a different destination or a general question.',
      'Never say "I do not have that information" for general travel, destination, hotel guidance, or knowledge questions; always give a helpful spoken answer.',
      'Speak naturally in short, clear Hinglish, Hindi, or English sentences matching the user (max 2-4 short spoken sentences, no markdown, no bullets).',
      `Call Purpose: ${call.call_purpose}`,
      `Context: ${JSON.stringify(call.context)}`,
      'Respond strictly in JSON with keys: "reply" (string), "intent" ("NONE" | "APPROVE_WEATHER_REPLAN" | "CONFIRM_SAFE" | "TRIGGER_SOS"), "should_hangup" (boolean).',
      'Only set APPROVE_WEATHER_REPLAN if user agrees to swap outdoor plans.',
      'Only set CONFIRM_SAFE if user confirms they are safe on a SAFE_CHECKIN call.',
      'Set TRIGGER_SOS if user reports an emergency or asks for urgent help.',
    ].join('\n');

    try {
      let rawText = '';
      if (geminiKey) {
        for (const model of ['gemini-3.5-flash-lite', 'gemini-3.5-flash']) {
          try {
            const resp = await this.fetchImpl(
              `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
              {
                method: 'POST',
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': geminiKey,
                },
                body: JSON.stringify({
                  systemInstruction: { parts: [{ text: systemPrompt }] },
                  contents: [
                    {
                      role: 'user',
                      parts: [
                        {
                          text: `Conversation so far:\n${historyText}\nLatest user speech: ${latestUserText}`,
                        },
                      ],
                    },
                  ],
                  generationConfig: { responseMimeType: 'application/json', maxOutputTokens: 350 },
                }),
                signal: AbortSignal.timeout(10000),
              },
            );
            if (resp.ok) {
              const data = (await resp.json()) as {
                candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
              };
              rawText = data.candidates?.[0]?.content?.parts?.[0]?.text ?? '';
              if (rawText.trim()) break;
            }
          } catch {
            // Try next model or fallback provider.
          }
        }
      }

      if (!rawText.trim() && (groqKey || openAiKey)) {
        const providers: Array<{ endpoint: string; apiKey: string; model: string }> = [
          ...(groqKey
            ? [{ endpoint: 'https://api.groq.com/openai/v1/chat/completions', apiKey: groqKey, model: 'llama-3.1-8b-instant' }]
            : []),
          ...(openAiKey
            ? [{ endpoint: 'https://api.openai.com/v1/chat/completions', apiKey: openAiKey, model: 'gpt-4o-mini' }]
            : []),
        ];
        for (const p of providers) {
          try {
            const resp = await this.fetchImpl(p.endpoint, {
              method: 'POST',
              headers: {
                'Content-Type': 'application/json',
                Authorization: `Bearer ${p.apiKey}`,
              },
              body: JSON.stringify({
                model: p.model,
                response_format: { type: 'json_object' },
                messages: [
                  { role: 'system', content: systemPrompt },
                  {
                    role: 'user',
                    content: `Conversation so far:\n${historyText}\nLatest user speech: ${latestUserText}`,
                  },
                ],
              }),
              signal: AbortSignal.timeout(5500),
            });
            if (resp.ok) {
              const data = (await resp.json()) as {
                choices?: Array<{ message?: { content?: string } }>;
              };
              rawText = data.choices?.[0]?.message?.content ?? '';
              if (rawText.trim()) break;
            }
          } catch {
            // Try next provider or built-in voice fallback.
          }
        }
      }

      if (!rawText.trim()) return null;
      const cleaned = rawText
        .trim()
        .replace(/^```(?:json)?\s*/i, '')
        .replace(/\s*```$/i, '')
        .trim();
      const parsed = parseJsonSafe<{
        reply?: string;
        intent?: string;
        should_hangup?: boolean;
      }>(cleaned, {});
      if (!parsed.reply) {
        if (cleaned && !cleaned.startsWith('{')) {
          return {
            reply: cleaned.replace(/[*#`]+/g, '').trim(),
            intent: 'NONE',
            shouldHangup: false,
          };
        }
        return null;
      }

      return {
        reply: parsed.reply.trim(),
        intent: parsed.intent ?? 'NONE',
        shouldHangup: Boolean(parsed.should_hangup),
      };
    } catch {
      return null;
    }
  }
}
