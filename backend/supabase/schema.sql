-- Travora AI — Supabase (PostgreSQL + pgvector) Complete Database Schema
-- Run this in Supabase Dashboard -> SQL Editor (or run `npm run db:setup` in backend/).

-- 1. Extensions
CREATE EXTENSION IF NOT EXISTS vector;

-- 2. User Registrations (Profile & Onboarding Data)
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

-- 3. User Logins (Credentials & Login Audit Tracking)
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

-- 4. Trips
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

-- Migrate legacy `users` table (if present) into `user_registrations` + `user_logins`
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

-- 4. Itinerary Activities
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

-- 5. Group Expenses & Settlements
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

-- Idempotent column upgrades for existing Supabase projects
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS custom_shares_json TEXT;
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS is_settlement INTEGER NOT NULL DEFAULT 0;

-- 6. Smart Packing Checklist
CREATE TABLE IF NOT EXISTS packing_items (
  id TEXT PRIMARY KEY,
  trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  checked INTEGER NOT NULL DEFAULT 0,
  weather_triggered INTEGER NOT NULL DEFAULT 0
);

-- 7. Bookings & Ticket Vault (Flights, Trains, Buses, Stays, Transfers, Permits/Passes)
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

-- 8. RAG Local Insider & Scam-Shield Knowledge Base (pgvector · 768-dim Gemini embeddings)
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

-- 9. n8n Webhook Alert Logs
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

-- 10. MCP Tool Execution Audit Logs
CREATE TABLE IF NOT EXISTS mcp_tool_logs (
  id TEXT PRIMARY KEY,
  tool_name TEXT NOT NULL,
  arguments_json TEXT NOT NULL,
  result_summary TEXT NOT NULL,
  created_at TEXT NOT NULL
);

-- 11. Voice Calls & Full Conversation Proof Recording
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

ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS conversation_log TEXT NOT NULL DEFAULT '';
ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS recording_url TEXT;
ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS flagged_abuse INTEGER NOT NULL DEFAULT 0;
ALTER TABLE voice_calls ADD COLUMN IF NOT EXISTS flagged_reason TEXT;

-- 12. WhatsApp AI Conversations (Full Chat + User Identity + Date/Time)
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

-- Indexes for fast queries & pgvector HNSW similarity search
CREATE INDEX IF NOT EXISTS idx_user_registrations_email ON user_registrations (email);
CREATE INDEX IF NOT EXISTS idx_user_logins_email ON user_logins (email);
CREATE INDEX IF NOT EXISTS idx_trips_created_by ON trips (created_by);
CREATE INDEX IF NOT EXISTS idx_activities_trip_day ON activities (trip_id, day, sort_order);
CREATE INDEX IF NOT EXISTS idx_expenses_trip_created ON expenses (trip_id, created_at);
CREATE INDEX IF NOT EXISTS idx_packing_trip ON packing_items (trip_id);
CREATE INDEX IF NOT EXISTS idx_bookings_trip_created ON bookings (trip_id, created_at);
CREATE INDEX IF NOT EXISTS idx_n8n_alerts_trip_created ON n8n_alerts (trip_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_whatsapp_ai_chats_phone ON whatsapp_ai_chats (whatsapp_number, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_whatsapp_ai_chats_user ON whatsapp_ai_chats (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rag_guides_dest ON rag_guides (destination);
CREATE INDEX IF NOT EXISTS idx_rag_guides_type ON rag_guides (type);
CREATE INDEX IF NOT EXISTS idx_rag_guides_embedding_cosine
  ON rag_guides USING hnsw (embedding vector_cosine_ops);

-- Native pgvector RPC helper for Supabase clients / SQL callers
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

-- Automatic updated_at trigger on trips
CREATE OR REPLACE FUNCTION travora_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := NOW()::TEXT;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_trips_updated_at ON trips;
CREATE TRIGGER trg_trips_updated_at
  BEFORE UPDATE ON trips
  FOR EACH ROW
  EXECUTE FUNCTION travora_set_updated_at();

-- Row Level Security (RLS):
-- Backend connects via DATABASE_URL (`postgres` role) which bypasses RLS safely.
-- Enabling RLS blocks unauthenticated direct PostgREST `anon` mutations while allowing read access to public RAG guides.
ALTER TABLE user_registrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_logins ENABLE ROW LEVEL SECURITY;
ALTER TABLE trips ENABLE ROW LEVEL SECURITY;
ALTER TABLE activities ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE packing_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE rag_guides ENABLE ROW LEVEL SECURITY;
ALTER TABLE n8n_alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE mcp_tool_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE voice_calls ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_ai_chats ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read access to rag_guides" ON rag_guides;
CREATE POLICY "Public read access to rag_guides"
  ON rag_guides
  FOR SELECT
  TO anon, authenticated
  USING (true);
