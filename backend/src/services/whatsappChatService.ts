import crypto from 'node:crypto';
import type { DbClient } from '../db/client.ts';
import type { WhatsAppAiChatRecord } from '../types.ts';
import { normalizeWhatsAppPhone } from './authService.ts';
import type { RagService } from './ragService.ts';
import type { WeatherService } from './weatherService.ts';

interface WhatsAppChatRow extends Record<string, unknown> {
  id: string;
  user_id: string | null;
  user_name: string;
  user_email: string;
  password_hash: string;
  whatsapp_number: string;
  trip_id: string | null;
  destination: string;
  event_type: string;
  user_message: string;
  ai_reply: string;
  delivery_status: string;
  chat_date: string;
  chat_time: string;
  created_at: string;
}

interface UserIdentityRow extends Record<string, unknown> {
  id: string;
  name: string;
  email: string;
  whatsapp_phone: string;
  password_hash: string | null;
}

export function formatIstDateTime(date = new Date()): { chatDate: string; chatTime: string; iso: string } {
  const iso = date.toISOString();
  const chatDate = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Kolkata',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);
  const chatTime = new Intl.DateTimeFormat('en-IN', {
    timeZone: 'Asia/Kolkata',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: true,
  }).format(date);

  return { chatDate, chatTime, iso };
}

export class WhatsAppChatService {
  private readonly db: DbClient;
  private readonly ragService: RagService;
  private readonly weatherService: WeatherService;

  constructor(db: DbClient, ragService: RagService, weatherService: WeatherService) {
    this.db = db;
    this.ragService = ragService;
    this.weatherService = weatherService;
  }

  private mapRow(row: WhatsAppChatRow): WhatsAppAiChatRecord {
    return {
      id: row.id,
      user_id: row.user_id,
      user_name: row.user_name,
      user_email: row.user_email,
      password_hash: row.password_hash ? '[REDACTED]' : '',
      whatsapp_number: row.whatsapp_number,
      trip_id: row.trip_id,
      destination: row.destination,
      event_type: row.event_type,
      user_message: row.user_message,
      ai_reply: row.ai_reply,
      delivery_status: row.delivery_status,
      chat_date: row.chat_date,
      chat_time: row.chat_time,
      created_at: row.created_at,
    };
  }

  private async resolveUserIdentity(input: {
    user_id?: string | null;
    email?: string;
    whatsapp_number?: string;
  }): Promise<UserIdentityRow | null> {
    if (input.user_id) {
      const byId = await this.db.queryOne<UserIdentityRow>(
        `SELECT r.id, r.name, r.email, r.whatsapp_phone, l.password_hash
         FROM user_registrations r
         LEFT JOIN user_logins l ON l.user_id = r.id
         WHERE r.id = ?`,
        [input.user_id],
      );
      if (byId) return byId;
    }

    if (input.email) {
      const byEmail = await this.db.queryOne<UserIdentityRow>(
        `SELECT r.id, r.name, r.email, r.whatsapp_phone, l.password_hash
         FROM user_registrations r
         LEFT JOIN user_logins l ON l.user_id = r.id
         WHERE r.email = ?`,
        [input.email.trim().toLowerCase()],
      );
      if (byEmail) return byEmail;
    }

    if (input.whatsapp_number) {
      const normalized = normalizeWhatsAppPhone(input.whatsapp_number);
      if (normalized) {
        const byPhone = await this.db.queryOne<UserIdentityRow>(
          `SELECT r.id, r.name, r.email, r.whatsapp_phone, l.password_hash
           FROM user_registrations r
           LEFT JOIN user_logins l ON l.user_id = r.id
           WHERE r.whatsapp_phone = ?`,
          [normalized],
        );
        if (byPhone) return byPhone;
      }
    }

    return null;
  }

  async logChat(input: {
    id?: string;
    user_id?: string | null;
    user_name?: string;
    user_email?: string;
    whatsapp_number: string;
    trip_id?: string | null;
    destination?: string;
    event_type?: string;
    user_message: string;
    ai_reply: string;
    delivery_status?: string;
    chat_date?: string;
    chat_time?: string;
    created_at?: string;
  }): Promise<WhatsAppAiChatRecord> {
    const normalizedPhone = normalizeWhatsAppPhone(input.whatsapp_number);
    const identity = await this.resolveUserIdentity({
      user_id: input.user_id,
      email: input.user_email,
      whatsapp_number: normalizedPhone,
    });

    const id = input.id ?? `wachat-${crypto.randomUUID().slice(0, 8)}`;
    const userId = identity?.id ?? null;
    const userName = input.user_name?.trim() || identity?.name || 'Traveler';
    const userEmail = input.user_email?.trim().toLowerCase() || identity?.email || '';
    const passwordHash = identity?.password_hash ?? 'UNREGISTERED_WHATSAPP_USER';

    let validTripId: string | null = null;
    if (input.trip_id) {
      const tripRow = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [
        input.trip_id,
      ]);
      if (tripRow) validTripId = tripRow.id;
    }

    const dt = formatIstDateTime(input.created_at ? new Date(input.created_at) : new Date());
    const chatDate = input.chat_date?.trim() || dt.chatDate;
    const chatTime = input.chat_time?.trim() || dt.chatTime;
    const createdAt = input.created_at?.trim() || dt.iso;

    await this.db.execute(
      `INSERT INTO whatsapp_ai_chats
       (id, user_id, user_name, user_email, password_hash, whatsapp_number, trip_id, destination,
        event_type, user_message, ai_reply, delivery_status, chat_date, chat_time, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        id,
        userId,
        userName,
        userEmail,
        passwordHash,
        normalizedPhone || identity?.whatsapp_phone || '',
        validTripId,
        input.destination?.trim() || '',
        input.event_type?.trim() || 'USER_QUERY',
        input.user_message.trim(),
        input.ai_reply.trim(),
        input.delivery_status?.trim() || 'SENT',
        chatDate,
        chatTime,
        createdAt,
      ],
    );

    const row = (await this.db.queryOne<WhatsAppChatRow>(
      'SELECT * FROM whatsapp_ai_chats WHERE id = ?',
      [id],
    ))!;
    return this.mapRow(row);
  }

  async generateAndLogAiReply(input: {
    user_id?: string | null;
    user_name?: string;
    user_email?: string;
    whatsapp_number: string;
    trip_id?: string | null;
    destination?: string;
    user_message: string;
  }): Promise<WhatsAppAiChatRecord> {
    const dest = input.destination?.trim() || '';
    const ragMatches = await this.ragService.search({
      query: input.user_message,
      destination: dest ? dest.split(',')[0] : undefined,
      limit: 2,
    });

    const lower = input.user_message.toLowerCase();
    let aiReply = '';

    if (/weather|rain|storm|mausam|barish|forecast/.test(lower)) {
      const targetDest = dest || ragMatches[0]?.destination || 'Goa, India';
      const advisory = await this.weatherService.probeAdvisory({
        destination: targetDest,
        weather_condition: 'AUTO',
      });
      aiReply = [
        `Weather Update (${advisory.destination}): ${advisory.condition}, ${advisory.temperature_c}°C.`,
        `Risk Level: ${advisory.risk_level} (${advisory.risk_score}/100).`,
        `${advisory.advisory}`,
        `Indoor Backup: ${advisory.indoor_alternative}`,
      ].join(' ');
    } else if (ragMatches.length > 0) {
      const top = ragMatches[0];
      aiReply = [
        `[${top.type}] ${top.title} (${top.destination}): ${top.summary}`,
        `Action Advice: ${top.action_advice}`,
        `Source: ${top.source_ref}`,
      ].join(' ');
    } else {
      aiReply = `Travora AI Concierge: Received "${input.user_message}". Ask about Goa, Manali, Ujjain, Jaipur, Ladakh, Kerala, Rishikesh, or Udaipur scams, permits, packing, or weather!`;
    }

    return this.logChat({
      user_id: input.user_id,
      user_name: input.user_name,
      user_email: input.user_email,
      whatsapp_number: input.whatsapp_number,
      trip_id: input.trip_id,
      destination: dest || ragMatches[0]?.destination || '',
      event_type: 'AI_CONCIERGE',
      user_message: input.user_message,
      ai_reply: aiReply,
      delivery_status: 'SENT',
    });
  }

  async listChats(filters: {
    whatsapp_number?: string;
    user_id?: string;
    trip_id?: string;
    limit?: number;
  } = {}): Promise<WhatsAppAiChatRecord[]> {
    const clauses: string[] = [];
    const params: unknown[] = [];

    if (filters.whatsapp_number) {
      clauses.push('whatsapp_number = ?');
      params.push(normalizeWhatsAppPhone(filters.whatsapp_number));
    }
    if (filters.user_id) {
      clauses.push('user_id = ?');
      params.push(filters.user_id);
    }
    if (filters.trip_id) {
      clauses.push('trip_id = ?');
      params.push(filters.trip_id);
    }

    const where = clauses.length > 0 ? `WHERE ${clauses.join(' AND ')}` : '';
    const limit = Math.min(Math.max(filters.limit ?? 50, 1), 200);
    params.push(limit);

    const rows = await this.db.query<WhatsAppChatRow>(
      `SELECT * FROM whatsapp_ai_chats ${where} ORDER BY created_at DESC LIMIT ?`,
      params,
    );
    return rows.map((r) => this.mapRow(r));
  }
}
