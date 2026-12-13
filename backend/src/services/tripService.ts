import crypto from 'node:crypto';
import {
  DEFAULT_PACKING_ITEMS,
  DESTINATION_PROFILES,
  matchDestinationProfile,
} from '../data/seedCatalog.ts';
import type { DbClient } from '../db/client.ts';
import type {
  ActivityCategory,
  BookingType,
  ItineraryActivity,
  N8nAlertRecord,
  PackingItem,
  SettlementSummary,
  TripBooking,
  TripExpense,
  TripPlan,
} from '../types.ts';
import type { RagService } from './ragService.ts';
import { calculateMinSettlement, parseNaturalExpense } from './settlementService.ts';
import type { WeatherService } from './weatherService.ts';

interface TripRow extends Record<string, unknown> {
  id: string;
  destination: string;
  vibe: string;
  days: number;
  total_budget: number;
  members_json: string;
  weather_status: string;
  weather_risk_score: number;
  is_disruption_active: number;
  distance_km: number;
  temperature_c: number;
  airport_code: string;
  stay_name: string;
  flight_duration: string;
  created_by: string | null;
  created_at: string;
  updated_at: string;
}

interface ActivityRow extends Record<string, unknown> {
  id: string;
  trip_id: string;
  day: number;
  time_slot: string;
  title: string;
  location: string;
  category: ActivityCategory;
  is_outdoor: number;
  estimated_cost: number;
  safety_score: number;
  insider_tip: string;
  is_swapped_for_weather: number;
  original_title: string | null;
}

interface ExpenseRow extends Record<string, unknown> {
  id: string;
  trip_id: string;
  title: string;
  paid_by: string;
  amount: number;
  split_among_json: string;
  category: string;
  timestamp_label: string;
  custom_shares_json?: string | null;
  is_settlement?: number;
  created_at: string;
}

interface PackingRow extends Record<string, unknown> {
  id: string;
  trip_id: string;
  name: string;
  category: string;
  checked: number;
  weather_triggered: number;
}

interface BookingRow extends Record<string, unknown> {
  id: string;
  trip_id: string;
  type: BookingType;
  title: string;
  provider: string;
  pnr_or_ref: string;
  status: string;
  date_label: string;
  departure_time: string;
  arrival_time: string;
  duration_label: string;
  origin_code: string;
  origin_city: string;
  dest_code: string;
  dest_city: string;
  seat_or_room: string;
  gate_or_terminal: string;
  location_query: string;
  price_inr: number;
  notes: string;
  is_user_added: number;
  raw_qr_data: string | null;
  passenger_name: string | null;
  verification_source: string | null;
  travel_date: string | null;
  is_expired: number;
  expiry_label: string | null;
  created_at: string;
}

interface AlertRow extends Record<string, unknown> {
  id: string;
  trip_id: string | null;
  event_type: string;
  destination: string | null;
  risk_level: string;
  payload_json: string;
  status: string;
  created_at: string;
}

export function parseTripPrompt(prompt: string, fallbackDestination = 'Manali, Himachal') {
  const raw = prompt.trim();
  const lower = raw.toLowerCase();

  const daysMatch = lower.match(/(\d+)\s*(?:days?|d\b)/);
  const hasWeek = lower.includes('week');
  const days = daysMatch
    ? Math.min(Math.max(Number.parseInt(daysMatch[1], 10) || 4, 2), 7)
    : hasWeek
      ? 7
      : 4;

  let budget = 22000;
  const kMatch = lower.match(/(\d+(?:\.\d+)?)\s*k\b/);
  const numBudgetMatch = lower.match(/(?:under|budget|within|below|₹|rs\.?|inr)\s*([\d,]+)/);
  if (kMatch) {
    budget = Math.min(Math.max(Number.parseFloat(kMatch[1]) * 1000, 5000), 150000);
  } else if (numBudgetMatch) {
    const cleaned = numBudgetMatch[1].replace(/,/g, '');
    budget = Math.min(Math.max(Number.parseFloat(cleaned) || 22000, 5000), 150000);
  }

  let vibe = 'AI Smart Plan';
  if (/adventure|trek|thrill/.test(lower)) vibe = 'Mountain Escape';
  else if (/beach|coast|island/.test(lower)) vibe = 'Coastal + Thrill';
  else if (/heritage|fort|royal|palace/.test(lower)) vibe = 'Heritage & Royal';
  else if (/spiritual|temple|peace|yoga|jyotirlinga/.test(lower)) vibe = 'Spiritual & Peace';
  else if (/food|cafe|culture/.test(lower)) vibe = 'Food & Culture';
  else if (/budget|backpack|cheap/.test(lower)) vibe = 'Budget Backpack';

  const matched = matchDestinationProfile(raw);
  const destination = matched?.canonical_name ?? fallbackDestination;

  return { destination, days, budget, vibe };
}

export class TripService {
  private readonly db: DbClient;
  private readonly ragService: RagService;
  private readonly weatherService: WeatherService;

  constructor(db: DbClient, ragService: RagService, weatherService: WeatherService) {
    this.db = db;
    this.ragService = ragService;
    this.weatherService = weatherService;
  }

  private mapTripRow(row: TripRow): TripPlan {
    return {
      id: row.id,
      destination: row.destination,
      vibe: row.vibe,
      days: Number(row.days),
      total_budget: Number(row.total_budget),
      members: JSON.parse(row.members_json) as string[],
      weather_status: row.weather_status,
      weather_risk_score: Number(row.weather_risk_score),
      is_disruption_active: Number(row.is_disruption_active) === 1,
      distance_km: Number(row.distance_km),
      temperature_c: Number(row.temperature_c),
      airport_code: row.airport_code,
      stay_name: row.stay_name,
      flight_duration: row.flight_duration,
      created_by: row.created_by,
      created_at: row.created_at,
      updated_at: row.updated_at,
    };
  }

  private mapActivityRow(row: ActivityRow): ItineraryActivity {
    return {
      id: row.id,
      trip_id: row.trip_id,
      day: Number(row.day),
      time_slot: row.time_slot,
      title: row.title,
      location: row.location,
      category: row.category,
      is_outdoor: Number(row.is_outdoor) === 1,
      estimated_cost: Number(row.estimated_cost),
      safety_score: Number(row.safety_score),
      insider_tip: row.insider_tip,
      is_swapped_for_weather: Number(row.is_swapped_for_weather) === 1,
      original_title: row.original_title,
    };
  }

  private mapExpenseRow(row: ExpenseRow): TripExpense {
    let customShares: Record<string, number> | null = null;
    if (row.custom_shares_json) {
      try {
        customShares = JSON.parse(row.custom_shares_json) as Record<string, number>;
      } catch {
        customShares = null;
      }
    }
    return {
      id: row.id,
      trip_id: row.trip_id,
      title: row.title,
      paid_by: row.paid_by,
      amount: Number(row.amount),
      split_among: JSON.parse(row.split_among_json) as string[],
      category: row.category,
      timestamp_label: row.timestamp_label,
      custom_shares: customShares,
      is_settlement: Number(row.is_settlement ?? 0) === 1,
      created_at: row.created_at,
    };
  }

  private mapPackingRow(row: PackingRow): PackingItem {
    return {
      id: row.id,
      trip_id: row.trip_id,
      name: row.name,
      category: row.category,
      checked: Number(row.checked) === 1,
      weather_triggered: Number(row.weather_triggered) === 1,
    };
  }

  private mapBookingRow(row: BookingRow): TripBooking {
    return {
      id: row.id,
      trip_id: row.trip_id,
      type: row.type,
      title: row.title,
      provider: row.provider,
      pnr_or_ref: row.pnr_or_ref,
      status: row.status,
      date_label: row.date_label,
      departure_time: row.departure_time,
      arrival_time: row.arrival_time,
      duration_label: row.duration_label,
      origin_code: row.origin_code,
      origin_city: row.origin_city,
      dest_code: row.dest_code,
      dest_city: row.dest_city,
      seat_or_room: row.seat_or_room,
      gate_or_terminal: row.gate_or_terminal,
      location_query: row.location_query,
      price_inr: Number(row.price_inr),
      notes: row.notes,
      is_user_added: Number(row.is_user_added) === 1,
      raw_qr_data: row.raw_qr_data ?? null,
      passenger_name: row.passenger_name ?? null,
      verification_source: row.verification_source ?? null,
      travel_date: row.travel_date ?? null,
      is_expired: Number(row.is_expired ?? 0) === 1,
      expiry_label: row.expiry_label ?? null,
      created_at: row.created_at,
    };
  }

  async listTrips(): Promise<TripPlan[]> {
    const rows = await this.db.query<TripRow>('SELECT * FROM trips ORDER BY created_at DESC');
    return rows.map((row) => this.mapTripRow(row));
  }

  async getTripById(tripId: string): Promise<TripPlan | null> {
    const row = await this.db.queryOne<TripRow>('SELECT * FROM trips WHERE id = ?', [tripId]);
    if (!row) return null;

    const activityRows = await this.db.query<ActivityRow>(
      'SELECT * FROM activities WHERE trip_id = ? ORDER BY day ASC, sort_order ASC',
      [tripId],
    );
    const activities = activityRows.map((r) => this.mapActivityRow(r));
    const expenses = await this.listExpenses(tripId);
    const checklist = await this.getChecklist(tripId);
    const bookings = await this.listBookings(tripId);

    return {
      ...this.mapTripRow(row),
      activities,
      expenses,
      checklist,
      bookings,
    };
  }

  async createTrip(input: {
    prompt?: string;
    destination?: string;
    days?: number;
    total_budget?: number;
    vibe?: string;
    members?: string[];
    created_by?: string | null;
  }): Promise<TripPlan> {
    const parsed = input.prompt
      ? parseTripPrompt(input.prompt, input.destination ?? 'Manali, Himachal')
      : null;
    const rawDestination = input.destination?.trim() || parsed?.destination || 'Goa, India';
    const profile = matchDestinationProfile(rawDestination);

    const destination = profile?.canonical_name ?? rawDestination;
    const days = Math.min(Math.max(input.days ?? parsed?.days ?? 4, 1), 14);
    const totalBudget = input.total_budget ?? parsed?.budget ?? 24000;
    const vibe = input.vibe ?? parsed?.vibe ?? profile?.default_vibe ?? 'AI Smart Plan';
    const members =
      input.members && input.members.length > 0 ? input.members : ['Utkarsh', 'Rohan', 'Aman', 'Priya'];

    const slug = (profile?.key ?? destination.split(',')[0].toLowerCase().replace(/[^a-z0-9]/g, '')).toUpperCase();
    const tripId = `TRIP-${slug || 'CUSTOM'}-${crypto.randomUUID().slice(0, 4).toUpperCase()}`;
    const now = new Date().toISOString();

    await this.db.execute(
      `INSERT INTO trips
       (id, destination, vibe, days, total_budget, members_json, weather_status, weather_risk_score,
        is_disruption_active, distance_km, temperature_c, airport_code, stay_name, flight_duration,
        created_by, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        tripId,
        destination,
        vibe,
        days,
        totalBudget,
        JSON.stringify(members),
        profile?.weather_status ?? 'Pleasant Weather · 24°C',
        profile?.risk_score ?? 18,
        profile?.base_distance_km ?? 160,
        profile?.temperature_c ?? 24,
        profile?.airport_code ?? 'DEL',
        profile?.stay_name ?? `${destination.split(',')[0]} Boutique Stay`,
        profile?.flight_duration ?? '1h 45m',
        input.created_by ?? null,
        now,
        now,
      ],
    );

    const spots =
      profile?.spots.filter((s) => s.day <= days) ??
      Array.from({ length: Math.min(days, 4) }, (_, idx) => ({
        day: idx + 1,
        time_slot: idx % 2 === 0 ? '10:00 AM' : '04:00 PM',
        title: `${destination.split(',')[0]} Heritage & Local Discovery (Day ${idx + 1})`,
        location: destination,
        category: (idx % 2 === 0 ? 'Heritage' : 'Food') as ActivityCategory,
        is_outdoor: idx % 2 === 0,
        estimated_cost: 500,
        safety_score: 95,
        insider_tip: 'Verify local rates and check Scam-Shield tips in RAG Knowledge Base.',
      }));

    for (let index = 0; index < spots.length; index++) {
      const spot = spots[index];
      await this.db.execute(
        `INSERT INTO activities
         (id, trip_id, day, time_slot, title, location, category, is_outdoor, estimated_cost,
          safety_score, insider_tip, is_swapped_for_weather, original_title, sort_order)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, ?)`,
        [
          `${tripId.toLowerCase()}-act-${index + 1}`,
          tripId,
          spot.day,
          spot.time_slot,
          spot.title,
          spot.location,
          spot.category,
          spot.is_outdoor ? 1 : 0,
          spot.estimated_cost,
          spot.safety_score,
          spot.insider_tip,
          index,
        ],
      );
    }

    for (let index = 0; index < DEFAULT_PACKING_ITEMS.length; index++) {
      const item = DEFAULT_PACKING_ITEMS[index];
      await this.db.execute(
        `INSERT INTO packing_items (id, trip_id, name, category, checked, weather_triggered)
         VALUES (?, ?, ?, ?, ?, 0)`,
        [`${tripId.toLowerCase()}-pk-${index + 1}`, tripId, item.name, item.category, item.checked ? 1 : 0],
      );
    }

    const city = destination.split(',')[0].trim();
    const nights = Math.max(days - 1, 1);
    const rooms = Math.min(Math.max(Math.ceil(members.length / 2), 1), 4);
    const stayName = profile?.stay_name ?? `${city} Boutique Stay`;
    const airportCode = profile?.airport_code ?? 'DEL';
    await this.addBooking(tripId, {
      id: `bk-stay-${tripId}`,
      type: 'stay',
      title: stayName,
      provider: 'Travora Verified Stay',
      pnr_or_ref: `MMT-${849200 + city.length * 13}`,
      status: 'Confirmed',
      date_label: `${nights} Nights · ${members.length} Guests`,
      departure_time: 'Check-in 01:00 PM',
      arrival_time: 'Check-out 11:00 AM',
      duration_label: `${nights} Nights`,
      origin_code: airportCode,
      origin_city: city,
      dest_code: airportCode,
      dest_city: city,
      seat_or_room: `${rooms} Deluxe ${rooms === 1 ? 'Room' : 'Rooms'} · Breakfast incl.`,
      gate_or_terminal: 'Pay at Hotel / Prepaid',
      location_query: `${stayName}, ${destination}`,
      price_inr: nights * rooms * 2400,
      notes: `Free cancellation up to 24h prior. Carry valid Govt ID for all ${members.length} guests.`,
      is_user_added: false,
    });

    return (await this.getTripById(tripId))!;
  }

  async updateTrip(
    tripId: string,
    input: {
      members?: string[];
      total_budget?: number;
      vibe?: string;
    },
  ): Promise<TripPlan> {
    const existing = await this.db.queryOne<TripRow>('SELECT * FROM trips WHERE id = ?', [tripId]);
    if (!existing) throw new Error('TRIP_NOT_FOUND');

    const now = new Date().toISOString();
    const membersJson = input.members ? JSON.stringify(input.members) : existing.members_json;
    const budget = input.total_budget ?? Number(existing.total_budget);
    const vibe = input.vibe?.trim() || existing.vibe;

    await this.db.execute(
      'UPDATE trips SET members_json = ?, total_budget = ?, vibe = ?, updated_at = ? WHERE id = ?',
      [membersJson, budget, vibe, now, tripId],
    );

    return (await this.getTripById(tripId))!;
  }

  async deleteActivity(tripId: string, activityId: string): Promise<void> {
    const existing = await this.db.queryOne<{ id: string }>(
      'SELECT id FROM activities WHERE id = ? AND trip_id = ?',
      [activityId, tripId],
    );
    if (!existing) throw new Error('ACTIVITY_NOT_FOUND');

    await this.db.execute('DELETE FROM activities WHERE id = ? AND trip_id = ?', [activityId, tripId]);
    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [new Date().toISOString(), tripId]);
  }

  async addActivity(
    tripId: string,
    input: {
      day: number;
      time_slot: string;
      title: string;
      location: string;
      category: ActivityCategory;
      is_outdoor?: boolean;
      estimated_cost?: number;
      safety_score?: number;
      insider_tip?: string;
    },
  ): Promise<ItineraryActivity> {
    const trip = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [tripId]);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    const countRow = await this.db.queryOne<{ cnt: number | string }>(
      'SELECT COUNT(*) AS cnt FROM activities WHERE trip_id = ?',
      [tripId],
    );
    const id = `act-${crypto.randomUUID().slice(0, 8)}`;
    const isOutdoor = input.is_outdoor ?? input.category !== 'Indoor';

    await this.db.execute(
      `INSERT INTO activities
       (id, trip_id, day, time_slot, title, location, category, is_outdoor, estimated_cost,
        safety_score, insider_tip, is_swapped_for_weather, original_title, sort_order)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, ?)`,
      [
        id,
        tripId,
        input.day,
        input.time_slot,
        input.title,
        input.location,
        input.category,
        isOutdoor ? 1 : 0,
        input.estimated_cost ?? 400,
        input.safety_score ?? 94,
        input.insider_tip ?? 'Added via Travora Planning Studio.',
        Number(countRow?.cnt ?? 0),
      ],
    );

    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [new Date().toISOString(), tripId]);

    const row = (await this.db.queryOne<ActivityRow>('SELECT * FROM activities WHERE id = ?', [id]))!;
    return this.mapActivityRow(row);
  }

  async replanForWeather(
    tripId: string,
    options: { weather_condition?: string; day_number?: number } = {},
  ): Promise<{
    trip: TripPlan;
    swapped_activities: ItineraryActivity[];
    rag_references: Array<{ id: string; title: string; source_ref: string }>;
    advisory: Awaited<ReturnType<WeatherService['probeAdvisory']>>;
  }> {
    const trip = await this.getTripById(tripId);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    const condition = options.weather_condition ?? 'HEAVY_RAIN';
    const advisory = await this.weatherService.probeAdvisory({
      destination: trip.destination,
      day_number: options.day_number,
      weather_condition: condition,
    });

    const profile = matchDestinationProfile(trip.destination) ?? DESTINATION_PROFILES.goa;
    const ragMatches = await this.ragService.search({
      query: `rain indoor alternative ${trip.destination}`,
      destination: trip.destination.split(',')[0],
      limit: 3,
    });

    const outdoorRows = options.day_number
      ? await this.db.query<ActivityRow>(
          'SELECT * FROM activities WHERE trip_id = ? AND is_outdoor = 1 AND day = ?',
          [tripId, options.day_number],
        )
      : await this.db.query<ActivityRow>(
          'SELECT * FROM activities WHERE trip_id = ? AND is_outdoor = 1',
          [tripId],
        );

    const swappedIds: string[] = [];
    for (const act of outdoorRows) {
      const replacementTitle =
        Number(act.day) === 2 && profile.key === 'goa'
          ? 'Fontainhas Art Walk & Indoor Heritage Cafe Hop'
          : profile.indoor_fallback_title;
      const replacementLocation = profile.indoor_fallback_location;
      const tip = `Auto-swapped by RAG+MCP Disruption Shield (${advisory.condition}) for ${trip.destination}.`;

      await this.db.execute(
        `UPDATE activities
         SET title = ?, location = ?, category = 'Indoor', is_outdoor = 0,
             estimated_cost = ?, safety_score = 98, insider_tip = ?,
             is_swapped_for_weather = 1, original_title = COALESCE(original_title, ?)
         WHERE id = ?`,
        [replacementTitle, replacementLocation, 450, tip, act.title, act.id],
      );
      swappedIds.push(act.id);
    }

    const existingRainPack = await this.db.queryOne<{ id: string }>(
      'SELECT id FROM packing_items WHERE trip_id = ? AND weather_triggered = 1',
      [tripId],
    );
    if (!existingRainPack) {
      await this.db.execute(
        `INSERT INTO packing_items (id, trip_id, name, category, checked, weather_triggered)
         VALUES (?, ?, ?, 'Weather Shield', 0, 1)`,
        [`pk-${crypto.randomUUID().slice(0, 8)}`, tripId, 'Waterproof Rain Poncho & Dry Bag (Weather Alert)'],
      );
    }

    await this.db.execute(
      `UPDATE trips
       SET weather_status = ?, weather_risk_score = ?, is_disruption_active = 1, updated_at = ?
       WHERE id = ?`,
      [`${advisory.condition} Alert · ${advisory.temperature_c}°C`, advisory.risk_score, new Date().toISOString(), tripId],
    );

    const updatedTrip = (await this.getTripById(tripId))!;
    const swappedActivities = (updatedTrip.activities ?? []).filter((a) => swappedIds.includes(a.id));

    return {
      trip: updatedTrip,
      swapped_activities: swappedActivities,
      rag_references: ragMatches.map((g) => ({
        id: g.id,
        title: g.title,
        source_ref: g.source_ref,
      })),
      advisory,
    };
  }

  async listExpenses(tripId: string): Promise<TripExpense[]> {
    const trip = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [tripId]);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    const rows = await this.db.query<ExpenseRow>(
      'SELECT * FROM expenses WHERE trip_id = ? ORDER BY created_at ASC',
      [tripId],
    );
    return rows.map((r) => this.mapExpenseRow(r));
  }

  async addExpense(
    tripId: string,
    input: {
      natural_input?: string;
      title?: string;
      paid_by?: string;
      amount?: number;
      split_among?: string[];
      category?: string;
      timestamp_label?: string;
      custom_shares?: Record<string, number> | null;
      is_settlement?: boolean;
    },
  ): Promise<TripExpense> {
    const tripRow = await this.db.queryOne<{ members_json: string }>(
      'SELECT members_json FROM trips WHERE id = ?',
      [tripId],
    );
    if (!tripRow) throw new Error('TRIP_NOT_FOUND');

    const members = JSON.parse(tripRow.members_json) as string[];
    const parsed = input.natural_input ? parseNaturalExpense(input.natural_input, members) : null;

    const title = input.title?.trim() || parsed?.title || 'Group Expense';
    const paidBy = input.paid_by?.trim() || parsed?.paid_by || members[0] || 'Utkarsh';
    const amount = input.amount ?? parsed?.amount ?? 500;
    const splitAmong =
      input.split_among && input.split_among.length > 0 ? input.split_among : parsed?.split_among ?? members;
    const category = input.category?.trim() || parsed?.category || 'Misc';
    const timestampLabel = input.timestamp_label?.trim() || 'Just now';
    const customSharesJson =
      input.custom_shares && Object.keys(input.custom_shares).length > 0
        ? JSON.stringify(input.custom_shares)
        : null;
    const isSettlement = input.is_settlement ? 1 : 0;
    const id = `exp-${crypto.randomUUID().slice(0, 8)}`;
    const now = new Date().toISOString();

    await this.db.execute(
      `INSERT INTO expenses
       (id, trip_id, title, paid_by, amount, split_among_json, category, timestamp_label, custom_shares_json, is_settlement, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        id,
        tripId,
        title,
        paidBy,
        amount,
        JSON.stringify(splitAmong),
        category,
        timestampLabel,
        customSharesJson,
        isSettlement,
        now,
      ],
    );

    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [now, tripId]);

    const row = (await this.db.queryOne<ExpenseRow>('SELECT * FROM expenses WHERE id = ?', [id]))!;
    return this.mapExpenseRow(row);
  }

  async updateExpense(
    tripId: string,
    expenseId: string,
    patch: {
      title?: string;
      paid_by?: string;
      amount?: number;
      split_among?: string[];
      category?: string;
      timestamp_label?: string;
      custom_shares?: Record<string, number> | null;
    },
  ): Promise<TripExpense> {
    const existing = await this.db.queryOne<ExpenseRow>(
      'SELECT * FROM expenses WHERE id = ? AND trip_id = ?',
      [expenseId, tripId],
    );
    if (!existing) throw new Error('EXPENSE_NOT_FOUND');

    const title = patch.title?.trim() || existing.title;
    const paidBy = patch.paid_by?.trim() || existing.paid_by;
    const amount = patch.amount ?? Number(existing.amount);
    const splitAmongJson = patch.split_among ? JSON.stringify(patch.split_among) : existing.split_among_json;
    const category = patch.category?.trim() || existing.category;
    const timestampLabel = patch.timestamp_label?.trim() || existing.timestamp_label;
    const customSharesJson =
      patch.custom_shares !== undefined
        ? patch.custom_shares && Object.keys(patch.custom_shares).length > 0
          ? JSON.stringify(patch.custom_shares)
          : null
        : existing.custom_shares_json ?? null;

    await this.db.execute(
      `UPDATE expenses
       SET title = ?, paid_by = ?, amount = ?, split_among_json = ?, category = ?, timestamp_label = ?, custom_shares_json = ?
       WHERE id = ? AND trip_id = ?`,
      [title, paidBy, amount, splitAmongJson, category, timestampLabel, customSharesJson, expenseId, tripId],
    );
    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [new Date().toISOString(), tripId]);

    const row = (await this.db.queryOne<ExpenseRow>('SELECT * FROM expenses WHERE id = ?', [expenseId]))!;
    return this.mapExpenseRow(row);
  }

  async deleteExpense(tripId: string, expenseId: string): Promise<void> {
    const existing = await this.db.queryOne<{ id: string }>(
      'SELECT id FROM expenses WHERE id = ? AND trip_id = ?',
      [expenseId, tripId],
    );
    if (!existing) throw new Error('EXPENSE_NOT_FOUND');

    await this.db.execute('DELETE FROM expenses WHERE id = ? AND trip_id = ?', [expenseId, tripId]);
    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [new Date().toISOString(), tripId]);
  }

  async listBookings(tripId: string): Promise<TripBooking[]> {
    const trip = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [tripId]);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    const rows = await this.db.query<BookingRow>(
      'SELECT * FROM bookings WHERE trip_id = ? ORDER BY is_user_added DESC, created_at ASC',
      [tripId],
    );
    return rows.map((r) => this.mapBookingRow(r));
  }

  async addBooking(
    tripId: string,
    input: {
      id?: string;
      type: BookingType;
      title: string;
      provider: string;
      pnr_or_ref: string;
      status: string;
      date_label: string;
      departure_time: string;
      arrival_time: string;
      duration_label: string;
      origin_code: string;
      origin_city: string;
      dest_code: string;
      dest_city: string;
      seat_or_room: string;
      gate_or_terminal: string;
      location_query: string;
      price_inr?: number;
      notes?: string;
      is_user_added?: boolean;
      raw_qr_data?: string | null;
      passenger_name?: string | null;
      verification_source?: string | null;
      travel_date?: string | null;
      is_expired?: boolean;
      expiry_label?: string | null;
    },
  ): Promise<TripBooking> {
    const trip = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [tripId]);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    const id = input.id?.trim() || `bk-${crypto.randomUUID().slice(0, 8)}`;
    const now = new Date().toISOString();

    await this.db.execute(
      `INSERT INTO bookings
       (id, trip_id, type, title, provider, pnr_or_ref, status, date_label, departure_time,
        arrival_time, duration_label, origin_code, origin_city, dest_code, dest_city,
        seat_or_room, gate_or_terminal, location_query, price_inr, notes, is_user_added,
        raw_qr_data, passenger_name, verification_source, travel_date, is_expired, expiry_label, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (id) DO UPDATE SET
         type = EXCLUDED.type,
         title = EXCLUDED.title,
         provider = EXCLUDED.provider,
         pnr_or_ref = EXCLUDED.pnr_or_ref,
         status = EXCLUDED.status,
         date_label = EXCLUDED.date_label,
         departure_time = EXCLUDED.departure_time,
         arrival_time = EXCLUDED.arrival_time,
         duration_label = EXCLUDED.duration_label,
         origin_code = EXCLUDED.origin_code,
         origin_city = EXCLUDED.origin_city,
         dest_code = EXCLUDED.dest_code,
         dest_city = EXCLUDED.dest_city,
         seat_or_room = EXCLUDED.seat_or_room,
         gate_or_terminal = EXCLUDED.gate_or_terminal,
         location_query = EXCLUDED.location_query,
         price_inr = EXCLUDED.price_inr,
         notes = EXCLUDED.notes,
         is_user_added = EXCLUDED.is_user_added,
         raw_qr_data = EXCLUDED.raw_qr_data,
         passenger_name = EXCLUDED.passenger_name,
         verification_source = EXCLUDED.verification_source,
         travel_date = EXCLUDED.travel_date,
         is_expired = EXCLUDED.is_expired,
         expiry_label = EXCLUDED.expiry_label`,
      [
        id,
        tripId,
        input.type,
        input.title,
        input.provider,
        input.pnr_or_ref,
        input.status,
        input.date_label,
        input.departure_time,
        input.arrival_time,
        input.duration_label,
        input.origin_code,
        input.origin_city,
        input.dest_code,
        input.dest_city,
        input.seat_or_room,
        input.gate_or_terminal,
        input.location_query,
        input.price_inr ?? 0,
        input.notes ?? '',
        input.is_user_added ? 1 : 0,
        input.raw_qr_data ?? null,
        input.passenger_name ?? null,
        input.verification_source ?? null,
        input.travel_date ?? null,
        input.is_expired ? 1 : 0,
        input.expiry_label ?? null,
        now,
      ],
    );

    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [now, tripId]);

    const row = (await this.db.queryOne<BookingRow>('SELECT * FROM bookings WHERE id = ?', [id]))!;
    return this.mapBookingRow(row);
  }

  async updateBooking(
    tripId: string,
    bookingId: string,
    patch: Partial<{
      type: BookingType;
      title: string;
      provider: string;
      pnr_or_ref: string;
      status: string;
      date_label: string;
      departure_time: string;
      arrival_time: string;
      duration_label: string;
      origin_code: string;
      origin_city: string;
      dest_code: string;
      dest_city: string;
      seat_or_room: string;
      gate_or_terminal: string;
      location_query: string;
      price_inr: number;
      notes: string;
      travel_date: string | null;
      is_expired: boolean;
      expiry_label: string | null;
    }>,
  ): Promise<TripBooking> {
    const existing = await this.db.queryOne<BookingRow>(
      'SELECT * FROM bookings WHERE id = ? AND trip_id = ?',
      [bookingId, tripId],
    );
    if (!existing) throw new Error('BOOKING_NOT_FOUND');

    await this.db.execute(
      `UPDATE bookings SET
        type = ?, title = ?, provider = ?, pnr_or_ref = ?, status = ?, date_label = ?,
        departure_time = ?, arrival_time = ?, duration_label = ?, origin_code = ?,
        origin_city = ?, dest_code = ?, dest_city = ?, seat_or_room = ?, gate_or_terminal = ?,
        location_query = ?, price_inr = ?, notes = ?, travel_date = ?, is_expired = ?, expiry_label = ?
       WHERE id = ? AND trip_id = ?`,
      [
        patch.type ?? existing.type,
        patch.title ?? existing.title,
        patch.provider ?? existing.provider,
        patch.pnr_or_ref ?? existing.pnr_or_ref,
        patch.status ?? existing.status,
        patch.date_label ?? existing.date_label,
        patch.departure_time ?? existing.departure_time,
        patch.arrival_time ?? existing.arrival_time,
        patch.duration_label ?? existing.duration_label,
        patch.origin_code ?? existing.origin_code,
        patch.origin_city ?? existing.origin_city,
        patch.dest_code ?? existing.dest_code,
        patch.dest_city ?? existing.dest_city,
        patch.seat_or_room ?? existing.seat_or_room,
        patch.gate_or_terminal ?? existing.gate_or_terminal,
        patch.location_query ?? existing.location_query,
        patch.price_inr ?? Number(existing.price_inr),
        patch.notes ?? existing.notes,
        patch.travel_date !== undefined ? patch.travel_date : existing.travel_date,
        patch.is_expired !== undefined ? (patch.is_expired ? 1 : 0) : Number(existing.is_expired),
        patch.expiry_label !== undefined ? patch.expiry_label : existing.expiry_label,
        bookingId,
        tripId,
      ],
    );
    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [new Date().toISOString(), tripId]);

    const row = (await this.db.queryOne<BookingRow>('SELECT * FROM bookings WHERE id = ?', [bookingId]))!;
    return this.mapBookingRow(row);
  }

  async deleteBooking(tripId: string, bookingId: string): Promise<void> {
    const existing = await this.db.queryOne<{ id: string }>(
      'SELECT id FROM bookings WHERE id = ? AND trip_id = ?',
      [bookingId, tripId],
    );
    if (!existing) throw new Error('BOOKING_NOT_FOUND');

    await this.db.execute('DELETE FROM bookings WHERE id = ? AND trip_id = ?', [bookingId, tripId]);
    await this.db.execute('UPDATE trips SET updated_at = ? WHERE id = ?', [new Date().toISOString(), tripId]);
  }

  async getSettlement(tripId: string): Promise<SettlementSummary> {
    const tripRow = await this.db.queryOne<{ members_json: string }>(
      'SELECT members_json FROM trips WHERE id = ?',
      [tripId],
    );
    if (!tripRow) throw new Error('TRIP_NOT_FOUND');

    const members = JSON.parse(tripRow.members_json) as string[];
    const expenses = await this.listExpenses(tripId);
    return calculateMinSettlement(tripId, members, expenses);
  }

  async getChecklist(tripId: string): Promise<PackingItem[]> {
    const trip = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [tripId]);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    const rows = await this.db.query<PackingRow>('SELECT * FROM packing_items WHERE trip_id = ?', [tripId]);
    return rows.map((r) => this.mapPackingRow(r));
  }

  async updateChecklist(
    tripId: string,
    input: {
      item_id?: string;
      checked?: boolean;
      add_item?: { name: string; category?: string; weather_triggered?: boolean };
    },
  ): Promise<PackingItem[]> {
    const trip = await this.db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', [tripId]);
    if (!trip) throw new Error('TRIP_NOT_FOUND');

    if (input.item_id) {
      const existing = await this.db.queryOne<PackingRow>(
        'SELECT * FROM packing_items WHERE id = ? AND trip_id = ?',
        [input.item_id, tripId],
      );
      if (!existing) throw new Error('CHECKLIST_ITEM_NOT_FOUND');
      const nextChecked =
        input.checked !== undefined ? (input.checked ? 1 : 0) : Number(existing.checked) === 1 ? 0 : 1;
      await this.db.execute('UPDATE packing_items SET checked = ? WHERE id = ?', [nextChecked, input.item_id]);
    }

    if (input.add_item) {
      const id = `pk-${crypto.randomUUID().slice(0, 8)}`;
      await this.db.execute(
        `INSERT INTO packing_items (id, trip_id, name, category, checked, weather_triggered)
         VALUES (?, ?, ?, ?, 0, ?)`,
        [
          id,
          tripId,
          input.add_item.name.trim(),
          input.add_item.category?.trim() || 'Essentials',
          input.add_item.weather_triggered ? 1 : 0,
        ],
      );
    }

    return this.getChecklist(tripId);
  }

  async recordN8nAlert(input: {
    trip_id?: string | null;
    event_type: string;
    destination?: string | null;
    risk_level?: string;
    payload: Record<string, unknown>;
    status?: string;
  }): Promise<N8nAlertRecord> {
    const id = `alt-${crypto.randomUUID().slice(0, 8)}`;
    const createdAt = new Date().toISOString();
    const riskLevel = input.risk_level ?? 'INFO';
    const status = input.status ?? 'PROCESSED';

    await this.db.execute(
      `INSERT INTO n8n_alerts (id, trip_id, event_type, destination, risk_level, payload_json, status, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        id,
        input.trip_id ?? null,
        input.event_type,
        input.destination ?? null,
        riskLevel,
        JSON.stringify(input.payload),
        status,
        createdAt,
      ],
    );

    const row = (await this.db.queryOne<AlertRow>('SELECT * FROM n8n_alerts WHERE id = ?', [id]))!;
    return {
      id: row.id,
      trip_id: row.trip_id,
      event_type: row.event_type,
      destination: row.destination,
      risk_level: row.risk_level,
      payload: JSON.parse(row.payload_json) as Record<string, unknown>,
      status: row.status,
      created_at: row.created_at,
    };
  }

  async listAlerts(limit = 20): Promise<N8nAlertRecord[]> {
    const rows = await this.db.query<AlertRow>(
      'SELECT * FROM n8n_alerts ORDER BY created_at DESC LIMIT ?',
      [limit],
    );
    return rows.map((row) => ({
      id: row.id,
      trip_id: row.trip_id,
      event_type: row.event_type,
      destination: row.destination,
      risk_level: row.risk_level,
      payload: JSON.parse(row.payload_json) as Record<string, unknown>,
      status: row.status,
      created_at: row.created_at,
    }));
  }
}
