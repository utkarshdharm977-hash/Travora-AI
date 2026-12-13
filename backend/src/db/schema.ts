import type { DbClient } from './client.ts';

const SQLITE_SCHEMA_SQL = `
  CREATE TABLE IF NOT EXISTS user_registrations (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    whatsapp_phone TEXT NOT NULL DEFAULT '',
    role TEXT NOT NULL CHECK (role IN ('Organizer', 'Member', 'Guest')),
    upi_handle TEXT NOT NULL DEFAULT '',
    whatsapp_alerts_enabled INTEGER NOT NULL DEFAULT 1,
    registered_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS user_logins (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL UNIQUE REFERENCES user_registrations(id) ON DELETE CASCADE,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    login_count INTEGER NOT NULL DEFAULT 0,
    last_login_status TEXT NOT NULL DEFAULT 'REGISTERED',
    last_login_at TEXT,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS registration_otps (
    email TEXT PRIMARY KEY,
    whatsapp_phone TEXT NOT NULL,
    name TEXT NOT NULL,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('Organizer', 'Member', 'Guest')),
    whatsapp_alerts_enabled INTEGER NOT NULL DEFAULT 1,
    otp_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT NOT NULL,
    locked_until TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS password_reset_otps (
    email TEXT PRIMARY KEY,
    otp_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT NOT NULL,
    locked_until TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS trips (
    id TEXT PRIMARY KEY,
    destination TEXT NOT NULL,
    vibe TEXT NOT NULL,
    days INTEGER NOT NULL,
    total_budget REAL NOT NULL,
    members_json TEXT NOT NULL,
    weather_status TEXT NOT NULL,
    weather_risk_score INTEGER NOT NULL,
    is_disruption_active INTEGER NOT NULL DEFAULT 0,
    distance_km INTEGER NOT NULL DEFAULT 142,
    temperature_c INTEGER NOT NULL DEFAULT 26,
    airport_code TEXT NOT NULL DEFAULT 'IXC',
    stay_name TEXT NOT NULL DEFAULT 'Heritage Boutique Stay',
    flight_duration TEXT NOT NULL DEFAULT '1h 55m',
    created_by TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS activities (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    day INTEGER NOT NULL,
    time_slot TEXT NOT NULL,
    title TEXT NOT NULL,
    location TEXT NOT NULL,
    category TEXT NOT NULL,
    is_outdoor INTEGER NOT NULL,
    estimated_cost REAL NOT NULL,
    safety_score INTEGER NOT NULL,
    insider_tip TEXT NOT NULL,
    is_swapped_for_weather INTEGER NOT NULL DEFAULT 0,
    original_title TEXT,
    sort_order INTEGER NOT NULL DEFAULT 0
  );

  CREATE TABLE IF NOT EXISTS expenses (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    paid_by TEXT NOT NULL,
    amount REAL NOT NULL,
    split_among_json TEXT NOT NULL,
    category TEXT NOT NULL,
    timestamp_label TEXT NOT NULL,
    custom_shares_json TEXT,
    is_settlement INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS packing_items (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    checked INTEGER NOT NULL DEFAULT 0,
    weather_triggered INTEGER NOT NULL DEFAULT 0
  );

  CREATE TABLE IF NOT EXISTS bookings (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('flight', 'train', 'bus', 'stay', 'transfer', 'pass')),
    title TEXT NOT NULL,
    provider TEXT NOT NULL,
    pnr_or_ref TEXT NOT NULL,
    status TEXT NOT NULL,
    date_label TEXT NOT NULL,
    departure_time TEXT NOT NULL,
    arrival_time TEXT NOT NULL,
    duration_label TEXT NOT NULL,
    origin_code TEXT NOT NULL,
    origin_city TEXT NOT NULL,
    dest_code TEXT NOT NULL,
    dest_city TEXT NOT NULL,
    seat_or_room TEXT NOT NULL,
    gate_or_terminal TEXT NOT NULL,
    location_query TEXT NOT NULL,
    price_inr REAL NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    is_user_added INTEGER NOT NULL DEFAULT 0,
    raw_qr_data TEXT,
    passenger_name TEXT,
    verification_source TEXT,
    travel_date TEXT,
    is_expired INTEGER NOT NULL DEFAULT 0,
    expiry_label TEXT,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS rag_guides (
    id TEXT PRIMARY KEY,
    destination TEXT NOT NULL,
    title TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE')),
    summary TEXT NOT NULL,
    action_advice TEXT NOT NULL,
    source_ref TEXT NOT NULL,
    tags_json TEXT NOT NULL,
    embedding_json TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS n8n_alerts (
    id TEXT PRIMARY KEY,
    trip_id TEXT,
    event_type TEXT NOT NULL,
    destination TEXT,
    risk_level TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    status TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS mcp_tool_logs (
    id TEXT PRIMARY KEY,
    tool_name TEXT NOT NULL,
    arguments_json TEXT NOT NULL,
    result_summary TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS voice_calls (
    id TEXT PRIMARY KEY,
    trip_id TEXT,
    user_id TEXT,
    user_name TEXT NOT NULL DEFAULT 'Traveler',
    phone_number TEXT NOT NULL DEFAULT '',
    call_purpose TEXT NOT NULL,
    preferred_channel TEXT NOT NULL DEFAULT 'HYBRID_SIM_FIRST',
    active_channel TEXT NOT NULL DEFAULT 'SIM',
    status TEXT NOT NULL,
    fallback_triggered INTEGER NOT NULL DEFAULT 0,
    fallback_reason TEXT,
    twilio_call_sid TEXT,
    language TEXT NOT NULL DEFAULT 'en-IN',
    context_json TEXT NOT NULL,
    transcript_json TEXT NOT NULL,
    conversation_log TEXT NOT NULL DEFAULT '',
    recording_url TEXT,
    flagged_abuse INTEGER NOT NULL DEFAULT 0,
    flagged_reason TEXT,
    outcome_summary TEXT,
    action_taken TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS whatsapp_ai_chats (
    id TEXT PRIMARY KEY,
    user_id TEXT REFERENCES user_registrations(id) ON DELETE SET NULL,
    user_name TEXT NOT NULL DEFAULT 'Traveler',
    user_email TEXT NOT NULL DEFAULT '',
    password_hash TEXT NOT NULL DEFAULT '',
    whatsapp_number TEXT NOT NULL,
    trip_id TEXT REFERENCES trips(id) ON DELETE SET NULL,
    destination TEXT NOT NULL DEFAULT '',
    event_type TEXT NOT NULL DEFAULT 'USER_QUERY',
    user_message TEXT NOT NULL,
    ai_reply TEXT NOT NULL,
    delivery_status TEXT NOT NULL DEFAULT 'SENT',
    chat_date TEXT NOT NULL,
    chat_time TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  CREATE INDEX IF NOT EXISTS idx_activities_trip_day ON activities (trip_id, day, sort_order);
  CREATE INDEX IF NOT EXISTS idx_expenses_trip_created ON expenses (trip_id, created_at);
  CREATE INDEX IF NOT EXISTS idx_packing_trip ON packing_items (trip_id);
  CREATE INDEX IF NOT EXISTS idx_bookings_trip_created ON bookings (trip_id, created_at);
  CREATE INDEX IF NOT EXISTS idx_voice_calls_status ON voice_calls (status, created_at);
  CREATE INDEX IF NOT EXISTS idx_whatsapp_ai_chats_phone ON whatsapp_ai_chats (whatsapp_number, created_at);
  CREATE INDEX IF NOT EXISTS idx_whatsapp_ai_chats_user ON whatsapp_ai_chats (user_id, created_at);
  CREATE INDEX IF NOT EXISTS idx_registration_otps_phone ON registration_otps (whatsapp_phone);
`;

const POSTGRES_SCHEMA_SQL = `
  CREATE EXTENSION IF NOT EXISTS vector;

  CREATE TABLE IF NOT EXISTS user_registrations (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    whatsapp_phone TEXT NOT NULL DEFAULT '',
    role TEXT NOT NULL CHECK (role IN ('Organizer', 'Member', 'Guest')),
    upi_handle TEXT NOT NULL DEFAULT '',
    whatsapp_alerts_enabled INTEGER NOT NULL DEFAULT 1,
    registered_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS user_logins (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL UNIQUE REFERENCES user_registrations(id) ON DELETE CASCADE,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    login_count INTEGER NOT NULL DEFAULT 0,
    last_login_status TEXT NOT NULL DEFAULT 'REGISTERED',
    last_login_at TEXT,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS registration_otps (
    email TEXT PRIMARY KEY,
    whatsapp_phone TEXT NOT NULL,
    name TEXT NOT NULL,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('Organizer', 'Member', 'Guest')),
    whatsapp_alerts_enabled INTEGER NOT NULL DEFAULT 1,
    otp_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT NOT NULL,
    locked_until TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS password_reset_otps (
    email TEXT PRIMARY KEY,
    otp_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TEXT NOT NULL,
    locked_until TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS trips (
    id TEXT PRIMARY KEY,
    destination TEXT NOT NULL,
    vibe TEXT NOT NULL,
    days INTEGER NOT NULL,
    total_budget DOUBLE PRECISION NOT NULL,
    members_json TEXT NOT NULL,
    weather_status TEXT NOT NULL,
    weather_risk_score INTEGER NOT NULL,
    is_disruption_active INTEGER NOT NULL DEFAULT 0,
    distance_km INTEGER NOT NULL DEFAULT 142,
    temperature_c INTEGER NOT NULL DEFAULT 26,
    airport_code TEXT NOT NULL DEFAULT 'IXC',
    stay_name TEXT NOT NULL DEFAULT 'Heritage Boutique Stay',
    flight_duration TEXT NOT NULL DEFAULT '1h 55m',
    created_by TEXT REFERENCES user_registrations(id) ON DELETE SET NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  DO $$
  BEGIN
    IF EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = 'users'
    ) THEN
      INSERT INTO user_registrations (id, name, email, whatsapp_phone, role, upi_handle, whatsapp_alerts_enabled, registered_at)
      SELECT
        id,
        name,
        email,
        whatsapp_phone,
        role,
        LOWER(REGEXP_REPLACE(name, '[^a-zA-Z0-9]', '', 'g')) || '@okaxis',
        whatsapp_alerts_enabled,
        created_at
      FROM users
      ON CONFLICT (id) DO NOTHING;

      INSERT INTO user_logins (id, user_id, email, password_hash, login_count, last_login_status, last_login_at, created_at)
      SELECT
        'lgn-' || id,
        id,
        email,
        password_hash,
        0,
        'REGISTERED',
        NULL,
        created_at
      FROM users
      ON CONFLICT (user_id) DO NOTHING;

      ALTER TABLE trips DROP CONSTRAINT IF EXISTS trips_created_by_fkey;
      ALTER TABLE trips
        ADD CONSTRAINT trips_created_by_fkey
        FOREIGN KEY (created_by) REFERENCES user_registrations(id) ON DELETE SET NULL;

      DROP TABLE users CASCADE;
    END IF;
  END
  $$;

  CREATE TABLE IF NOT EXISTS activities (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    day INTEGER NOT NULL,
    time_slot TEXT NOT NULL,
    title TEXT NOT NULL,
    location TEXT NOT NULL,
    category TEXT NOT NULL,
    is_outdoor INTEGER NOT NULL,
    estimated_cost DOUBLE PRECISION NOT NULL,
    safety_score INTEGER NOT NULL,
    insider_tip TEXT NOT NULL,
    is_swapped_for_weather INTEGER NOT NULL DEFAULT 0,
    original_title TEXT,
    sort_order INTEGER NOT NULL DEFAULT 0
  );

  CREATE TABLE IF NOT EXISTS expenses (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    paid_by TEXT NOT NULL,
    amount DOUBLE PRECISION NOT NULL,
    split_among_json TEXT NOT NULL,
    category TEXT NOT NULL,
    timestamp_label TEXT NOT NULL,
    custom_shares_json TEXT,
    is_settlement INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL
  );

  ALTER TABLE expenses ADD COLUMN IF NOT EXISTS custom_shares_json TEXT;
  ALTER TABLE expenses ADD COLUMN IF NOT EXISTS is_settlement INTEGER NOT NULL DEFAULT 0;

  CREATE TABLE IF NOT EXISTS packing_items (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    checked INTEGER NOT NULL DEFAULT 0,
    weather_triggered INTEGER NOT NULL DEFAULT 0
  );

  CREATE TABLE IF NOT EXISTS bookings (
    id TEXT PRIMARY KEY,
    trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('flight', 'train', 'bus', 'stay', 'transfer', 'pass')),
    title TEXT NOT NULL,
    provider TEXT NOT NULL,
    pnr_or_ref TEXT NOT NULL,
    status TEXT NOT NULL,
    date_label TEXT NOT NULL,
    departure_time TEXT NOT NULL,
    arrival_time TEXT NOT NULL,
    duration_label TEXT NOT NULL,
    origin_code TEXT NOT NULL,
    origin_city TEXT NOT NULL,
    dest_code TEXT NOT NULL,
    dest_city TEXT NOT NULL,
    seat_or_room TEXT NOT NULL,
    gate_or_terminal TEXT NOT NULL,
    location_query TEXT NOT NULL,
    price_inr DOUBLE PRECISION NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    is_user_added INTEGER NOT NULL DEFAULT 0,
    raw_qr_data TEXT,
    passenger_name TEXT,
    verification_source TEXT,
    travel_date TEXT,
    is_expired INTEGER NOT NULL DEFAULT 0,
    expiry_label TEXT,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS rag_guides (
    id TEXT PRIMARY KEY,
    destination TEXT NOT NULL,
    title TEXT NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE')),
    summary TEXT NOT NULL,
    action_advice TEXT NOT NULL,
    source_ref TEXT NOT NULL,
    tags_json TEXT NOT NULL,
    embedding_json TEXT NOT NULL,
    embedding vector(768),
    created_at TEXT NOT NULL
  );

  DO $$
  DECLARE
    col_type TEXT;
  BEGIN
    SELECT format_type(a.atttypid, a.atttypmod) INTO col_type
    FROM pg_attribute a
    JOIN pg_class c ON a.attrelid = c.oid
    WHERE c.relname = 'rag_guides' AND a.attname = 'embedding' AND NOT a.attisdropped;

    IF col_type IS NOT NULL AND col_type <> 'vector(768)' THEN
      DROP INDEX IF EXISTS idx_rag_guides_embedding_cosine;
      ALTER TABLE rag_guides ALTER COLUMN embedding DROP DEFAULT;
      ALTER TABLE rag_guides ALTER COLUMN embedding TYPE vector(768) USING NULL;
    END IF;
  END
  $$;

  CREATE TABLE IF NOT EXISTS n8n_alerts (
    id TEXT PRIMARY KEY,
    trip_id TEXT,
    event_type TEXT NOT NULL,
    destination TEXT,
    risk_level TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    status TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS mcp_tool_logs (
    id TEXT PRIMARY KEY,
    tool_name TEXT NOT NULL,
    arguments_json TEXT NOT NULL,
    result_summary TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS voice_calls (
    id TEXT PRIMARY KEY,
    trip_id TEXT,
    user_id TEXT,
    user_name TEXT NOT NULL DEFAULT 'Traveler',
    phone_number TEXT NOT NULL DEFAULT '',
    call_purpose TEXT NOT NULL,
    preferred_channel TEXT NOT NULL DEFAULT 'HYBRID_SIM_FIRST',
    active_channel TEXT NOT NULL DEFAULT 'SIM',
    status TEXT NOT NULL,
    fallback_triggered INTEGER NOT NULL DEFAULT 0,
    fallback_reason TEXT,
    twilio_call_sid TEXT,
    language TEXT NOT NULL DEFAULT 'en-IN',
    context_json TEXT NOT NULL,
    transcript_json TEXT NOT NULL,
    conversation_log TEXT NOT NULL DEFAULT '',
    recording_url TEXT,
    flagged_abuse INTEGER NOT NULL DEFAULT 0,
    flagged_reason TEXT,
    outcome_summary TEXT,
    action_taken TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  );

  CREATE TABLE IF NOT EXISTS whatsapp_ai_chats (
    id TEXT PRIMARY KEY,
    user_id TEXT REFERENCES user_registrations(id) ON DELETE SET NULL,
    user_name TEXT NOT NULL DEFAULT 'Traveler',
    user_email TEXT NOT NULL DEFAULT '',
    password_hash TEXT NOT NULL DEFAULT '',
    whatsapp_number TEXT NOT NULL,
    trip_id TEXT REFERENCES trips(id) ON DELETE SET NULL,
    destination TEXT NOT NULL DEFAULT '',
    event_type TEXT NOT NULL DEFAULT 'USER_QUERY',
    user_message TEXT NOT NULL,
    ai_reply TEXT NOT NULL,
    delivery_status TEXT NOT NULL DEFAULT 'SENT',
    chat_date TEXT NOT NULL,
    chat_time TEXT NOT NULL,
    created_at TEXT NOT NULL
  );

  ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS conversation_log TEXT NOT NULL DEFAULT '';
  ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS recording_url TEXT;
  ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS flagged_abuse INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS flagged_reason TEXT;

  UPDATE voice_calls
  SET conversation_log = COALESCE(
    (
      SELECT STRING_AGG(
        '[' || COALESCE(elem->>'timestamp', '') || '] ' || UPPER(COALESCE(elem->>'speaker', 'speaker')) || ': ' || COALESCE(elem->>'text', ''),
        E'\n'
      )
      FROM jsonb_array_elements(
        CASE WHEN LEFT(LTRIM(transcript_json), 1) = '[' THEN transcript_json::jsonb ELSE '[]'::jsonb END
      ) AS elem
    ),
    ''
  )
  WHERE COALESCE(conversation_log, '') = '' AND COALESCE(transcript_json, '') <> '';

  CREATE INDEX IF NOT EXISTS idx_user_registrations_email ON user_registrations (email);
  CREATE INDEX IF NOT EXISTS idx_user_logins_email ON user_logins (email);
  CREATE INDEX IF NOT EXISTS idx_registration_otps_phone ON registration_otps (whatsapp_phone);
  CREATE INDEX IF NOT EXISTS idx_trips_created_by ON trips (created_by);
  CREATE INDEX IF NOT EXISTS idx_activities_trip_day ON activities (trip_id, day, sort_order);
  CREATE INDEX IF NOT EXISTS idx_expenses_trip_created ON expenses (trip_id, created_at);
  CREATE INDEX IF NOT EXISTS idx_packing_trip ON packing_items (trip_id);
  CREATE INDEX IF NOT EXISTS idx_bookings_trip_created ON bookings (trip_id, created_at);
  CREATE INDEX IF NOT EXISTS idx_n8n_alerts_trip_created ON n8n_alerts (trip_id, created_at DESC);
  CREATE INDEX IF NOT EXISTS idx_voice_calls_status ON voice_calls (status, created_at DESC);
  CREATE INDEX IF NOT EXISTS idx_whatsapp_ai_chats_phone ON whatsapp_ai_chats (whatsapp_number, created_at DESC);
  CREATE INDEX IF NOT EXISTS idx_whatsapp_ai_chats_user ON whatsapp_ai_chats (user_id, created_at DESC);
  CREATE INDEX IF NOT EXISTS idx_rag_guides_dest ON rag_guides (destination);
  CREATE INDEX IF NOT EXISTS idx_rag_guides_type ON rag_guides (type);
  CREATE INDEX IF NOT EXISTS idx_rag_guides_embedding_cosine
    ON rag_guides USING hnsw (embedding vector_cosine_ops);

  CREATE OR REPLACE FUNCTION match_rag_guides(
    query_embedding vector(768),
    filter_destination TEXT DEFAULT NULL,
    filter_type TEXT DEFAULT NULL,
    match_count INT DEFAULT 8
  )
  RETURNS TABLE (
    id TEXT,
    destination TEXT,
    title TEXT,
    type TEXT,
    summary TEXT,
    action_advice TEXT,
    source_ref TEXT,
    tags_json TEXT,
    similarity DOUBLE PRECISION
  )
  LANGUAGE sql STABLE
  AS $$
    SELECT
      rg.id,
      rg.destination,
      rg.title,
      rg.type,
      rg.summary,
      rg.action_advice,
      rg.source_ref,
      rg.tags_json,
      (1 - (rg.embedding <=> query_embedding))::DOUBLE PRECISION AS similarity
    FROM rag_guides rg
    WHERE rg.embedding IS NOT NULL
      AND (filter_destination IS NULL OR rg.destination ILIKE '%' || filter_destination || '%')
      AND (filter_type IS NULL OR rg.type = filter_type)
    ORDER BY rg.embedding <=> query_embedding
    LIMIT LEAST(GREATEST(match_count, 1), 30);
  $$;
`;

export async function initSchema(db: DbClient): Promise<void> {
  if (db.dialect === 'postgres') {
    await db.execScript(POSTGRES_SCHEMA_SQL);
    await ensureUniquePhoneIndex(db);
    return;
  }

  await db.execScript(SQLITE_SCHEMA_SQL);

  // Migrate legacy `users` table if present in an existing local SQLite DB.
  const legacyUsers = await db.queryOne<{ name: string }>(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'users'",
  );
  if (legacyUsers) {
    await db.execScript(`
      INSERT OR IGNORE INTO user_registrations
        (id, name, email, whatsapp_phone, role, upi_handle, whatsapp_alerts_enabled, registered_at)
      SELECT
        id, name, email, whatsapp_phone, role,
        LOWER(REPLACE(name, ' ', '')) || '@okaxis',
        whatsapp_alerts_enabled, created_at
      FROM users;

      INSERT OR IGNORE INTO user_logins
        (id, user_id, email, password_hash, login_count, last_login_status, last_login_at, created_at)
      SELECT
        'lgn-' || id, id, email, password_hash, 0, 'REGISTERED', NULL, created_at
      FROM users;

      DROP TABLE users;
    `);
  }

  const cols = await db.query<{ name: string }>('PRAGMA table_info(expenses)');
  const names = new Set(cols.map((c) => c.name));
  if (!names.has('custom_shares_json')) {
    await db.execScript('ALTER TABLE expenses ADD COLUMN custom_shares_json TEXT;');
  }
  if (!names.has('is_settlement')) {
    await db.execScript('ALTER TABLE expenses ADD COLUMN is_settlement INTEGER NOT NULL DEFAULT 0;');
  }

  const vcCols = await db.query<{ name: string }>('PRAGMA table_info(voice_calls)');
  const vcNames = new Set(vcCols.map((c) => c.name));
  if (!vcNames.has('conversation_log')) {
    await db.execScript("ALTER TABLE voice_calls ADD COLUMN conversation_log TEXT NOT NULL DEFAULT '';");
  }
  if (!vcNames.has('recording_url')) {
    await db.execScript('ALTER TABLE voice_calls ADD COLUMN recording_url TEXT;');
  }
  if (!vcNames.has('flagged_abuse')) {
    await db.execScript('ALTER TABLE voice_calls ADD COLUMN flagged_abuse INTEGER NOT NULL DEFAULT 0;');
  }
  if (!vcNames.has('flagged_reason')) {
    await db.execScript('ALTER TABLE voice_calls ADD COLUMN flagged_reason TEXT;');
  }

  await ensureUniquePhoneIndex(db);
}

async function ensureUniquePhoneIndex(db: DbClient): Promise<void> {
  try {
    await db.execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS idx_user_registrations_unique_phone ON user_registrations (whatsapp_phone) WHERE whatsapp_phone <> ''",
    );
  } catch (err) {
    // Allow legacy local DBs with pre-existing duplicate numbers to boot; AuthService still enforces 1:1 uniqueness.
    if (!process.env.NODE_TEST_CONTEXT) {
      console.warn('[Schema] Could not create unique phone index (legacy duplicates present):', err);
    }
  }
}
