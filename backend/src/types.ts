export type UserRole = 'Organizer' | 'Member' | 'Guest';

export type ActivityCategory =
  | 'Beach'
  | 'Adventure'
  | 'Indoor'
  | 'Food'
  | 'Heritage'
  | 'Picnic';

export interface UserRecord {
  id: string;
  name: string;
  email: string;
  whatsapp_phone: string;
  role: UserRole;
  whatsapp_alerts_enabled: boolean;
  upi_handle: string;
  created_at: string;
  login_count?: number;
  last_login_at?: string | null;
}

export interface ItineraryActivity {
  id: string;
  trip_id: string;
  day: number;
  time_slot: string;
  title: string;
  location: string;
  category: ActivityCategory;
  is_outdoor: boolean;
  estimated_cost: number;
  safety_score: number;
  insider_tip: string;
  is_swapped_for_weather: boolean;
  original_title: string | null;
}

export interface TripExpense {
  id: string;
  trip_id: string;
  title: string;
  paid_by: string;
  amount: number;
  split_among: string[];
  category: string;
  timestamp_label: string;
  custom_shares?: Record<string, number> | null;
  is_settlement?: boolean;
  created_at: string;
}

export type BookingType = 'flight' | 'train' | 'bus' | 'stay' | 'transfer' | 'pass';

export interface TripBooking {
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
  is_user_added: boolean;
  raw_qr_data: string | null;
  passenger_name: string | null;
  verification_source: string | null;
  travel_date: string | null;
  is_expired: boolean;
  expiry_label: string | null;
  created_at: string;
}

export interface SettlementTransfer {
  from: string;
  to: string;
  amount: number;
  upi_deep_link: string;
}

export interface SettlementSummary {
  trip_id: string;
  total_spent: number;
  balances: Record<string, number>;
  transfers: SettlementTransfer[];
}

export interface PackingItem {
  id: string;
  trip_id: string;
  name: string;
  category: string;
  checked: boolean;
  weather_triggered: boolean;
}

export interface TripPlan {
  id: string;
  destination: string;
  vibe: string;
  days: number;
  total_budget: number;
  members: string[];
  weather_status: string;
  weather_risk_score: number;
  is_disruption_active: boolean;
  distance_km: number;
  temperature_c: number;
  airport_code: string;
  stay_name: string;
  flight_duration: string;
  created_by: string | null;
  created_at: string;
  updated_at: string;
  activities?: ItineraryActivity[];
  expenses?: TripExpense[];
  checklist?: PackingItem[];
  bookings?: TripBooking[];
}

export type GuideType = 'SCAM_ALERT' | 'HIDDEN_GEM' | 'PERMIT_RULE';

export interface InsiderGuide {
  id: string;
  destination: string;
  title: string;
  type: GuideType;
  summary: string;
  action_advice: string;
  source_ref: string;
  tags: string[];
  similarity_score?: number;
}

export interface WeatherAdvisoryResult {
  destination: string;
  day_number: number;
  condition: string;
  temperature_c: number;
  risk_level: 'LOW' | 'HIGH' | 'CRITICAL';
  risk_score: number;
  requires_replan: boolean;
  advisory: string;
  indoor_alternative: string;
  source: 'open-meteo-live' | 'openclaw-catalog-fallback';
  checked_at: string;
}

export interface N8nAlertRecord {
  id: string;
  trip_id: string | null;
  event_type: string;
  destination: string | null;
  risk_level: string;
  payload: Record<string, unknown>;
  status: string;
  created_at: string;
}

export interface WhatsAppAiChatRecord {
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

export type CallPurpose =
  | 'WELCOME_ONBOARDING'
  | 'WEATHER_ALERT'
  | 'SAFE_CHECKIN'
  | 'SETTLEMENT_REMINDER'
  | 'CUSTOM';

export type CallPreferredChannel = 'HYBRID_SIM_FIRST' | 'SIM_ONLY' | 'INTERNET_ONLY';
export type CallActiveChannel = 'SIM' | 'INTERNET_CALL';

export type CallStatus =
  | 'INITIATED'
  | 'SIM_RINGING'
  | 'SIM_IN_PROGRESS'
  | 'RINGING_IN_APP'
  | 'IN_PROGRESS_IN_APP'
  | 'COMPLETED'
  | 'DECLINED'
  | 'FAILED';

export interface VoiceCallTurn {
  speaker: 'ai' | 'user';
  text: string;
  timestamp: string;
}

export interface VoiceCallRecord {
  id: string;
  trip_id: string | null;
  user_id: string | null;
  user_name: string;
  phone_number: string;
  call_purpose: CallPurpose;
  preferred_channel: CallPreferredChannel;
  active_channel: CallActiveChannel;
  status: CallStatus;
  fallback_triggered: boolean;
  fallback_reason: string | null;
  twilio_call_sid: string | null;
  language: string;
  context: Record<string, unknown>;
  transcript: VoiceCallTurn[];
  conversation_log: string;
  recording_url: string | null;
  flagged_abuse: boolean;
  flagged_reason: string | null;
  outcome_summary: string | null;
  action_taken: string | null;
  created_at: string;
  updated_at: string;
}
