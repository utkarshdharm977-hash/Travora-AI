import type { DbClient } from '../db/client.ts';
import type { ActivityCategory, GuideType } from '../types.ts';
import type { AuthService } from '../services/authService.ts';
import type { RagService } from '../services/ragService.ts';

export interface SeedActivity {
  day: number;
  time_slot: string;
  title: string;
  location: string;
  category: ActivityCategory;
  is_outdoor: boolean;
  estimated_cost: number;
  safety_score: number;
  insider_tip: string;
}

export interface DestinationProfile {
  key: string;
  canonical_name: string;
  airport_code: string;
  weather_status: string;
  temperature_c: number;
  risk_score: number;
  base_distance_km: number;
  stay_name: string;
  flight_duration: string;
  default_vibe: string;
  indoor_fallback_title: string;
  indoor_fallback_location: string;
  lat: number;
  lon: number;
  spots: SeedActivity[];
}

export const DESTINATION_PROFILES: Record<string, DestinationProfile> = {
  goa: {
    key: 'goa',
    canonical_name: 'Goa, India',
    airport_code: 'GOI',
    weather_status: 'Coastal Breeze · 29°C',
    temperature_c: 29,
    risk_score: 18,
    base_distance_km: 142,
    stay_name: 'Candolim Heritage Villa',
    flight_duration: '1h 20m',
    default_vibe: 'Coastal + Thrill',
    indoor_fallback_title: 'Fontainhas Art Walk & Panjim Heritage Cafe Hop',
    indoor_fallback_location: 'Panjim Latin Quarter',
    lat: 15.2993,
    lon: 74.124,
    spots: [
      {
        day: 1,
        time_slot: '09:30 AM',
        title: 'Fort Aguada & Sinquerim Lighthouse Walk',
        location: 'Candolim',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 200,
        safety_score: 96,
        insider_tip: 'Reach before 10 AM for clean views; avoid unofficial parking guides.',
      },
      {
        day: 1,
        time_slot: '05:00 PM',
        title: 'Anjuna Cliff Sunset & Shack Dinner',
        location: 'Anjuna Beach',
        category: 'Beach',
        is_outdoor: true,
        estimated_cost: 900,
        safety_score: 93,
        insider_tip: 'Confirm menu prices with GST before ordering seafood platters.',
      },
      {
        day: 2,
        time_slot: '10:30 AM',
        title: 'Calangute Parasailing & Jet Ski Session',
        location: 'Calangute Bay',
        category: 'Adventure',
        is_outdoor: true,
        estimated_cost: 1800,
        safety_score: 84,
        insider_tip: 'Use Goa Tourism registered water-sports counter only.',
      },
      {
        day: 2,
        time_slot: '04:00 PM',
        title: 'Fontainhas Latin Quarter Heritage Walk',
        location: 'Panjim',
        category: 'Indoor',
        is_outdoor: false,
        estimated_cost: 450,
        safety_score: 98,
        insider_tip: 'Try warm bebinca & filter coffee at Confeitaria 31 de Janeiro.',
      },
      {
        day: 3,
        time_slot: '09:00 AM',
        title: 'Sahakari Spice Plantation & Old Goa Basilica',
        location: 'Ponda / Old Goa',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 650,
        safety_score: 97,
        insider_tip: 'Spice tour includes traditional Goan lunch buffet.',
      },
      {
        day: 4,
        time_slot: '11:00 AM',
        title: 'Palolem Quiet Cove & Kayaking',
        location: 'South Goa',
        category: 'Beach',
        is_outdoor: true,
        estimated_cost: 700,
        safety_score: 95,
        insider_tip: 'Rent kayaks directly from beach co-op at ₹300/hour.',
      },
    ],
  },
  manali: {
    key: 'manali',
    canonical_name: 'Manali, Himachal',
    airport_code: 'KUU',
    weather_status: 'Crisp Mountain Sun · 11°C',
    temperature_c: 11,
    risk_score: 22,
    base_distance_km: 168,
    stay_name: 'Old Manali Cedar Chalet',
    flight_duration: '2h 15m',
    default_vibe: 'Mountain Escape',
    indoor_fallback_title: 'Himalayan Museum & Old Manali Artisan Cafe Hop',
    indoor_fallback_location: 'Old Manali',
    lat: 32.2432,
    lon: 77.1892,
    spots: [
      {
        day: 1,
        time_slot: '10:00 AM',
        title: 'Hadimba Devi Temple & Cedar Forest',
        location: 'Hadimba Road',
        category: 'Heritage',
        is_outdoor: false,
        estimated_cost: 150,
        safety_score: 97,
        insider_tip: 'Entry is free; take fixed-rate union auto (₹100).',
      },
      {
        day: 1,
        time_slot: '04:00 PM',
        title: 'Old Manali Cafes & Manu Temple Trail',
        location: 'Old Manali',
        category: 'Food',
        is_outdoor: true,
        estimated_cost: 650,
        safety_score: 95,
        insider_tip: 'Try fresh river trout & ginger-lemon-honey tea at Cafe 1947.',
      },
      {
        day: 2,
        time_slot: '08:30 AM',
        title: 'Solang Valley Paragliding & Snow Point',
        location: 'Solang Valley',
        category: 'Adventure',
        is_outdoor: true,
        estimated_cost: 2200,
        safety_score: 86,
        insider_tip: 'Ask for registered pilot license before flying.',
      },
      {
        day: 2,
        time_slot: '03:00 PM',
        title: 'Atal Tunnel & Sissu Waterfall Viewpoint',
        location: 'Lahaul Valley',
        category: 'Adventure',
        is_outdoor: true,
        estimated_cost: 1200,
        safety_score: 88,
        insider_tip: 'Return before 5 PM to avoid black-ice fog on mountain bends.',
      },
      {
        day: 3,
        time_slot: '11:00 AM',
        title: 'Vashisht Hot Springs & Himachali Dham',
        location: 'Vashisht',
        category: 'Food',
        is_outdoor: false,
        estimated_cost: 400,
        safety_score: 97,
        insider_tip: 'Public sulphur springs are free; try steamed Siddu nearby.',
      },
      {
        day: 4,
        time_slot: '10:30 AM',
        title: 'Naggar Castle & Roerich Art Gallery',
        location: 'Naggar',
        category: 'Heritage',
        is_outdoor: false,
        estimated_cost: 350,
        safety_score: 97,
        insider_tip: 'Castle entry ₹50; panoramic Kullu valley balcony.',
      },
    ],
  },
  ujjain: {
    key: 'ujjain',
    canonical_name: 'Ujjain, Madhya Pradesh',
    airport_code: 'IDR',
    weather_status: 'Clear Spiritual Breeze · 25°C',
    temperature_c: 25,
    risk_score: 14,
    base_distance_km: 55,
    stay_name: 'Mahakal Corridor Heritage Stay',
    flight_duration: '1h 15m',
    default_vibe: 'Spiritual & Peace',
    indoor_fallback_title: 'Mahakal Lok Museum Gallery & Temple Heritage Complex',
    indoor_fallback_location: 'Mahakal Corridor',
    lat: 23.1765,
    lon: 75.7885,
    spots: [
      {
        day: 1,
        time_slot: '06:00 AM',
        title: 'Mahakaleshwar Jyotirlinga & Mahakal Lok Walk',
        location: 'Mahakal Corridor',
        category: 'Heritage',
        is_outdoor: false,
        estimated_cost: 250,
        safety_score: 98,
        insider_tip: 'Book Shigra Darshan strictly via official shrimahakaleshwar.com portal.',
      },
      {
        day: 1,
        time_slot: '06:00 PM',
        title: 'Ram Ghat Shipra Evening Aarti',
        location: 'Ram Ghat',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 150,
        safety_score: 95,
        insider_tip: 'Reach 30 minutes early for steps view; avoid touts.',
      },
      {
        day: 2,
        time_slot: '10:00 AM',
        title: 'Kaliadeh Palace River Island Picnic',
        location: 'Shipra North',
        category: 'Picnic',
        is_outdoor: true,
        estimated_cost: 300,
        safety_score: 94,
        insider_tip: 'Calm riverside lawns ideal for group lunch & photography.',
      },
      {
        day: 3,
        time_slot: '09:00 AM',
        title: 'Sandipani Ashram & Tower Chowk Sarafa',
        location: 'Ujjain Central',
        category: 'Food',
        is_outdoor: false,
        estimated_cost: 400,
        safety_score: 97,
        insider_tip: 'Must-try Indore-Ujjain poha-jalebi & malai lassi.',
      },
    ],
  },
  jaipur: {
    key: 'jaipur',
    canonical_name: 'Jaipur, Rajasthan',
    airport_code: 'JAI',
    weather_status: 'Royal Heritage Sun · 27°C',
    temperature_c: 27,
    risk_score: 16,
    base_distance_km: 260,
    stay_name: 'Bani Park Courtyard Haveli',
    flight_duration: '1h 35m',
    default_vibe: 'Heritage & Royal',
    indoor_fallback_title: 'Albert Hall Museum & Johari Heritage Haveli Dining',
    indoor_fallback_location: 'Ram Niwas Garden',
    lat: 26.9124,
    lon: 75.7873,
    spots: [
      {
        day: 1,
        time_slot: '08:30 AM',
        title: 'Amer Fort & Panna Meena Stepwell',
        location: 'Amer',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 400,
        safety_score: 96,
        insider_tip: 'Use Student Composite Ticket for 5 monuments.',
      },
      {
        day: 1,
        time_slot: '05:00 PM',
        title: 'Nahargarh Fort Sunset Over Pink City',
        location: 'Aravalli Ridge',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 350,
        safety_score: 95,
        insider_tip: 'Padao open deck gives panoramic city lights at dusk.',
      },
      {
        day: 2,
        time_slot: '10:00 AM',
        title: 'Hawa Mahal, City Palace & Jantar Mantar',
        location: 'Old City',
        category: 'Heritage',
        is_outdoor: false,
        estimated_cost: 600,
        safety_score: 97,
        insider_tip: 'Start early and grab Pyaaz Kachori at Rawat Mishtan.',
      },
      {
        day: 3,
        time_slot: '11:30 AM',
        title: 'Albert Hall Museum & Bapu Bazaar Walk',
        location: 'Central Jaipur',
        category: 'Indoor',
        is_outdoor: false,
        estimated_cost: 500,
        safety_score: 97,
        insider_tip: 'Prefer fixed-rate Rajasthali govt emporium for textiles.',
      },
    ],
  },
  ladakh: {
    key: 'ladakh',
    canonical_name: 'Ladakh, India',
    airport_code: 'IXL',
    weather_status: 'High-Altitude Clear Sky · 6°C',
    temperature_c: 6,
    risk_score: 34,
    base_distance_km: 310,
    stay_name: 'Changspa Boutique Retreat',
    flight_duration: '1h 30m',
    default_vibe: 'Mountain Escape',
    indoor_fallback_title: 'Hall of Fame Museum & Leh Tibetan Kitchen',
    indoor_fallback_location: 'Leh Town',
    lat: 34.1526,
    lon: 77.5771,
    spots: [
      {
        day: 1,
        time_slot: '11:00 AM',
        title: 'Leh Market Acclimatization & Shanti Stupa',
        location: 'Leh',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 300,
        safety_score: 93,
        insider_tip: 'Rest first 24 hours & hydrate well before crossing high passes.',
      },
      {
        day: 2,
        time_slot: '08:00 AM',
        title: 'Khardung La Pass & Nubra Valley Dunes',
        location: 'Hunder',
        category: 'Adventure',
        is_outdoor: true,
        estimated_cost: 2400,
        safety_score: 86,
        insider_tip: 'Carry digital LAHDC Inner Line Permit PDF & postpaid SIM.',
      },
      {
        day: 3,
        time_slot: '09:00 AM',
        title: 'Pangong Lake Scenic Drive via Shyok',
        location: 'Pangong Tso',
        category: 'Adventure',
        is_outdoor: true,
        estimated_cost: 2100,
        safety_score: 85,
        insider_tip: 'Pack windproof jacket; temperature drops sharply near lake.',
      },
      {
        day: 4,
        time_slot: '10:30 AM',
        title: 'Hall of Fame Museum & Thiksey Monastery',
        location: 'Leh Valley',
        category: 'Indoor',
        is_outdoor: false,
        estimated_cost: 450,
        safety_score: 98,
        insider_tip: 'Try warm thukpa and apricot jam at Changspa cafes.',
      },
    ],
  },
  kerala: {
    key: 'kerala',
    canonical_name: 'Kerala, India',
    airport_code: 'COK',
    weather_status: 'Tropical Backwaters · 28°C',
    temperature_c: 28,
    risk_score: 26,
    base_distance_km: 190,
    stay_name: 'Fort Kochi Spice Courtyard',
    flight_duration: '1h 50m',
    default_vibe: 'Food & Culture',
    indoor_fallback_title: 'Kochi Folklore Museum & Ayurvedic Spa Session',
    indoor_fallback_location: 'Fort Kochi',
    lat: 9.9312,
    lon: 76.2673,
    spots: [
      {
        day: 1,
        time_slot: '10:00 AM',
        title: 'Fort Kochi Chinese Nets & Jew Town Walk',
        location: 'Fort Kochi',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 500,
        safety_score: 96,
        insider_tip: 'Visit Mattancherry Palace and spice warehouses.',
      },
      {
        day: 2,
        time_slot: '09:30 AM',
        title: 'Munnar Tea Gardens & Eravikulam Trail',
        location: 'Munnar',
        category: 'Picnic',
        is_outdoor: true,
        estimated_cost: 1100,
        safety_score: 94,
        insider_tip: 'Book Eravikulam entry slot online in advance.',
      },
      {
        day: 3,
        time_slot: '12:00 PM',
        title: 'Alleppey Backwater Houseboat Cruise',
        location: 'Alleppey',
        category: 'Beach',
        is_outdoor: true,
        estimated_cost: 2800,
        safety_score: 92,
        insider_tip: 'Verify DTPC rate sheet & AC hours in writing.',
      },
    ],
  },
  rishikesh: {
    key: 'rishikesh',
    canonical_name: 'Rishikesh, Uttarakhand',
    airport_code: 'DED',
    weather_status: 'Ganga Valley Breeze · 22°C',
    temperature_c: 22,
    risk_score: 19,
    base_distance_km: 230,
    stay_name: 'Tapovan Riverside Retreat',
    flight_duration: '1h 10m',
    default_vibe: 'Spiritual & Peace',
    indoor_fallback_title: 'Parmarth Niketan Yoga Hall & Riverside Acoustic Cafes',
    indoor_fallback_location: 'Tapovan / Swarg Ashram',
    lat: 30.0869,
    lon: 78.2676,
    spots: [
      {
        day: 1,
        time_slot: '05:30 PM',
        title: 'Triveni Ghat Ganga Aarti & Tapovan Walk',
        location: 'Rishikesh',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 150,
        safety_score: 97,
        insider_tip: 'Arrive by 5:15 PM for front steps seating.',
      },
      {
        day: 2,
        time_slot: '09:00 AM',
        title: 'Shivpuri Certified Ganga River Rafting',
        location: 'Shivpuri',
        category: 'Adventure',
        is_outdoor: true,
        estimated_cost: 1200,
        safety_score: 88,
        insider_tip: 'Confirm Uttarakhand Tourism operator badge & safety kayaker.',
      },
      {
        day: 3,
        time_slot: '10:30 AM',
        title: 'Neer Garh Waterfall & Beatles Ashram',
        location: 'Laxman Jhula',
        category: 'Picnic',
        is_outdoor: true,
        estimated_cost: 350,
        safety_score: 94,
        insider_tip: 'Wear grippy water shoes on rocky steps.',
      },
    ],
  },
  udaipur: {
    key: 'udaipur',
    canonical_name: 'Udaipur, Rajasthan',
    airport_code: 'UDR',
    weather_status: 'Lake City Breeze · 26°C',
    temperature_c: 26,
    risk_score: 15,
    base_distance_km: 210,
    stay_name: 'Lal Ghat Lakeview Haveli',
    flight_duration: '1h 25m',
    default_vibe: 'Heritage & Royal',
    indoor_fallback_title: 'Bagore Ki Haveli Folk Show & Vintage Car Museum',
    indoor_fallback_location: 'Gangaur Ghat',
    lat: 24.5854,
    lon: 73.7125,
    spots: [
      {
        day: 1,
        time_slot: '10:00 AM',
        title: 'City Palace & Lake Pichola Boat Ride',
        location: 'Old City',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 750,
        safety_score: 97,
        insider_tip: 'Board from Rameshwar Ghat municipal counter for official tariff.',
      },
      {
        day: 2,
        time_slot: '04:30 PM',
        title: 'Sajjangarh Monsoon Palace & Badi Lake Sunset',
        location: 'Badi',
        category: 'Heritage',
        is_outdoor: true,
        estimated_cost: 450,
        safety_score: 95,
        insider_tip: 'Bahubali Hills offers the best sunset panorama.',
      },
      {
        day: 3,
        time_slot: '06:30 PM',
        title: 'Bagore Ki Haveli Cultural Folk Show',
        location: 'Gangaur Ghat',
        category: 'Indoor',
        is_outdoor: false,
        estimated_cost: 250,
        safety_score: 98,
        insider_tip: 'Buy tickets at counter by 6:00 PM sharp.',
      },
    ],
  },
};

export function matchDestinationProfile(input: string): DestinationProfile | null {
  const lower = input.toLowerCase();
  for (const [key, profile] of Object.entries(DESTINATION_PROFILES)) {
    if (lower.includes(key) || lower.includes(profile.canonical_name.toLowerCase())) {
      return profile;
    }
  }
  return null;
}

export const INITIAL_RAG_GUIDES: Array<{
  id: string;
  destination: string;
  title: string;
  type: GuideType;
  summary: string;
  action_advice: string;
  source_ref: string;
  tags: string[];
}> = [
  {
    id: 'rag-1',
    destination: 'Goa',
    title: 'Scooter Rental Deposit & Scratch Scam Shield',
    type: 'SCAM_ALERT',
    summary: 'Unverified roadside rentals claim pre-existing scratches during return to withhold ₹3,000+ cash deposits.',
    action_advice: 'Record a timestamped 360° walkaround video before riding and never hand over original Aadhaar/Passport.',
    source_ref: 'rag/goa_scams.md · 96% match',
    tags: ['goa', 'scooter', 'scam', 'rental', 'deposit'],
  },
  {
    id: 'rag-2',
    destination: 'Goa',
    title: 'Fontainhas Rainy-Day & Heritage Cafe Circuit',
    type: 'HIDDEN_GEM',
    summary: 'Latin Quarter indoor bakeries, heritage art galleries, and Panjim state museum stay open during heavy coastal squalls.',
    action_advice: 'Swap beach/watersports slots to Fontainhas Walk + Confeitaria 31 de Janeiro when rain risk exceeds 60%.',
    source_ref: 'rag/goa_insider.md · 93% match',
    tags: ['goa', 'rain', 'indoor', 'fontainhas', 'cafe'],
  },
  {
    id: 'rag-3',
    destination: 'Manali',
    title: 'Rohtang / Atal Tunnel Permit & Black Ice Advisory',
    type: 'PERMIT_RULE',
    summary: 'Heavy snow or rain after 4 PM triggers sudden Lahaul valley fog and slippery road closures.',
    action_advice: 'Verify live Himachal Police & IMD advisory via OpenClaw before departing Old Manali.',
    source_ref: 'rag/himachal_permits.md · 95% match',
    tags: ['manali', 'permit', 'snow', 'weather', 'road'],
  },
  {
    id: 'rag-4',
    destination: 'Ujjain',
    title: 'Mahakal Bhasma Aarti & Official Darshan Pass',
    type: 'PERMIT_RULE',
    summary: 'Touts outside Mahakal Lok sell fake VIP Bhasma Aarti entry slips at ₹1,500+.',
    action_advice: 'Book free/₹250 Shigra Darshan & Bhasma Aarti strictly on official shrimahakaleshwar.com portal.',
    source_ref: 'rag/ujjain_mahakal.md · 98% match',
    tags: ['ujjain', 'mahakal', 'bhasma', 'temple', 'permit'],
  },
  {
    id: 'rag-5',
    destination: 'Ujjain',
    title: 'Shipra Boat Tariff & Kaliadeh Picnic Spot',
    type: 'HIDDEN_GEM',
    summary: 'Skip crowded Ram Ghat boat touts; Kaliadeh Palace river island offers clean lawns and calm Shipra streams.',
    action_advice: 'Carry your own water & picnic snacks to Kaliadeh Palace before 5 PM.',
    source_ref: 'rag/ujjain_insider.md · 94% match',
    tags: ['ujjain', 'shipra', 'picnic', 'kaliadeh', 'hidden'],
  },
  {
    id: 'rag-6',
    destination: 'Jaipur',
    title: 'Student Composite Entry Pass Trick',
    type: 'HIDDEN_GEM',
    summary: 'College ID unlocks composite entry across Amber Fort, Hawa Mahal, Jantar Mantar & Albert Hall at huge discount.',
    action_advice: 'Carry original College ID card and buy ticket at Amer counter before 9:30 AM.',
    source_ref: 'rag/jaipur_student_hacks.md · 94% match',
    tags: ['jaipur', 'student', 'ticket', 'budget', 'fort'],
  },
  {
    id: 'rag-7',
    destination: 'Ladakh',
    title: 'Inner Line Permit & Postpaid SIM Rule',
    type: 'PERMIT_RULE',
    summary: 'Prepaid mobile SIMs from outside J&K/Ladakh lose signal immediately at Leh airport; Pangong & Nubra require permit.',
    action_advice: 'Carry Airtel/BSNL postpaid SIM and download digital LAHDC permit PDF before leaving Leh.',
    source_ref: 'rag/ladakh_permits.md · 97% match',
    tags: ['ladakh', 'leh', 'permit', 'sim', 'pangong'],
  },
  {
    id: 'rag-8',
    destination: 'Kerala',
    title: 'Houseboat & Shikara Tariff Verification',
    type: 'SCAM_ALERT',
    summary: 'Unofficial dock brokers quote inflated private houseboat prices and skip AC hours overnight.',
    action_advice: 'Verify DTPC Alleppey approved rate sheet & confirm AC operating hours on written receipt.',
    source_ref: 'rag/kerala_backwaters.md · 94% match',
    tags: ['kerala', 'alleppey', 'houseboat', 'scam', 'ferry'],
  },
  {
    id: 'rag-9',
    destination: 'Rishikesh',
    title: 'Certified Ganga Rafting & Ashram Timings',
    type: 'HIDDEN_GEM',
    summary: 'Unlicensed roadside rafting stalls skip safety kayakers on Grade III+ rapids near Marine Drive.',
    action_advice: 'Book only Uttarakhand Tourism registered rafting operators with helmet & safety raft.',
    source_ref: 'rag/rishikesh_safety.md · 93% match',
    tags: ['rishikesh', 'rafting', 'ganga', 'safety', 'spiritual'],
  },
  {
    id: 'rag-10',
    destination: 'Udaipur',
    title: 'Sunset Boat Queue & Heritage Ghat Eats',
    type: 'HIDDEN_GEM',
    summary: 'Private hotel jetty rides charge 3x the official government ferry rate at Lake Pichola.',
    action_advice: 'Board from Rameshwar Ghat municipal counter before 4:15 PM for sunset views.',
    source_ref: 'rag/udaipur_insider.md · 92% match',
    tags: ['udaipur', 'lake', 'boat', 'budget', 'heritage'],
  },
];

export const DEFAULT_PACKING_ITEMS = [
  { name: 'College ID + Aadhaar / Driving License', category: 'Docs', checked: true },
  { name: '20,000mAh Power Bank + Type-C Cable', category: 'Tech', checked: true },
  { name: 'SPF 50 Sunscreen & Polarized Sunglasses', category: 'Essentials', checked: false },
  { name: 'First-Aid Kit + Motion Sickness Tabs', category: 'Essentials', checked: false },
  { name: 'Offline Maps Downloaded (Google Maps)', category: 'Tech', checked: false },
];

export async function seedInitialData(
  db: DbClient,
  authService: AuthService,
  ragService: RagService,
): Promise<void> {
  const userRow = await db.queryOne<{ cnt: number | string }>(
    'SELECT COUNT(*) AS cnt FROM user_registrations',
  );
  if (Number(userRow?.cnt ?? 0) === 0) {
    await authService.register({
      id: 'usr-utkarsh',
      name: 'Utkarsh',
      email: 'utkarsh@travora.ai',
      password: 'travora-demo-pass',
      whatsapp_phone: '918087412366',
      role: 'Organizer',
    });
    await authService.register({
      id: 'usr-rohan',
      name: 'Rohan',
      email: 'rohan@travora.ai',
      password: 'travora-demo-pass',
      whatsapp_phone: '919876543210',
      role: 'Member',
    });
    await authService.register({
      id: 'usr-guest',
      name: 'Guest Viewer',
      email: 'guest@travora.ai',
      password: 'travora-demo-pass',
      whatsapp_phone: '',
      role: 'Guest',
    });
  }

  if ((await ragService.countGuides()) === 0) {
    for (const guide of INITIAL_RAG_GUIDES) {
      await ragService.addGuide(guide);
    }
  } else {
    await ragService.backfillEmbeddings();
  }

  const tripRow = await db.queryOne<{ cnt: number | string }>('SELECT COUNT(*) AS cnt FROM trips');
  if (Number(tripRow?.cnt ?? 0) === 0) {
    const goa = DESTINATION_PROFILES.goa;
    const now = new Date().toISOString();
    const tripId = 'TRIP-GOA-2026';

    await db.execute(
      `INSERT INTO trips
       (id, destination, vibe, days, total_budget, members_json, weather_status, weather_risk_score,
        is_disruption_active, distance_km, temperature_c, airport_code, stay_name, flight_duration,
        created_by, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        tripId,
        goa.canonical_name,
        goa.default_vibe,
        4,
        24000,
        JSON.stringify(['Utkarsh', 'Rohan', 'Aman', 'Priya']),
        goa.weather_status,
        goa.risk_score,
        goa.base_distance_km,
        goa.temperature_c,
        goa.airport_code,
        goa.stay_name,
        goa.flight_duration,
        'usr-utkarsh',
        now,
        now,
      ],
    );

    for (let index = 0; index < goa.spots.length; index++) {
      const spot = goa.spots[index];
      await db.execute(
        `INSERT INTO activities
         (id, trip_id, day, time_slot, title, location, category, is_outdoor, estimated_cost,
          safety_score, insider_tip, is_swapped_for_weather, original_title, sort_order)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, ?)`,
        [
          `goa-${index + 1}`,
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

    const seedExpenses = [
      {
        id: 'exp-1',
        title: 'Candolim Villa Advance',
        paid_by: 'Utkarsh',
        amount: 6400,
        split_among: ['Utkarsh', 'Rohan', 'Aman', 'Priya'],
        category: 'Stay',
        label: 'Day 1 · 09:00 AM',
      },
      {
        id: 'exp-2',
        title: 'Scooter Rentals (4 Bikes)',
        paid_by: 'Rohan',
        amount: 2400,
        split_among: ['Utkarsh', 'Rohan', 'Aman', 'Priya'],
        category: 'Transport',
        label: 'Day 1 · 11:30 AM',
      },
      {
        id: 'exp-3',
        title: 'Anjuna Shack Dinner',
        paid_by: 'Priya',
        amount: 1800,
        split_among: ['Utkarsh', 'Rohan', 'Priya'],
        category: 'Food',
        label: 'Day 1 · 08:45 PM',
      },
    ];

    for (const exp of seedExpenses) {
      await db.execute(
        `INSERT INTO expenses
         (id, trip_id, title, paid_by, amount, split_among_json, category, timestamp_label, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        [
          exp.id,
          tripId,
          exp.title,
          exp.paid_by,
          exp.amount,
          JSON.stringify(exp.split_among),
          exp.category,
          exp.label,
          now,
        ],
      );
    }

    for (let index = 0; index < DEFAULT_PACKING_ITEMS.length; index++) {
      const item = DEFAULT_PACKING_ITEMS[index];
      await db.execute(
        `INSERT INTO packing_items (id, trip_id, name, category, checked, weather_triggered)
         VALUES (?, ?, ?, ?, ?, 0)`,
        [`pk-${index + 1}`, tripId, item.name, item.category, item.checked ? 1 : 0],
      );
    }
  }

  const bookingRow = await db.queryOne<{ cnt: number | string }>('SELECT COUNT(*) AS cnt FROM bookings');
  const goaTrip = await db.queryOne<{ id: string }>('SELECT id FROM trips WHERE id = ?', ['TRIP-GOA-2026']);
  if (Number(bookingRow?.cnt ?? 0) === 0 && goaTrip) {
    const goa = DESTINATION_PROFILES.goa;
    const tripId = goaTrip.id;
    const now = new Date().toISOString();
    const seedBookings = [
      {
        id: `bk-stay-${tripId}`,
        type: 'stay',
        title: goa.stay_name,
        provider: 'Airbnb Verified',
        pnr_or_ref: 'MMT-849252',
        status: 'Confirmed',
        date_label: '3 Nights · 4 Guests',
        departure_time: 'Check-in 01:00 PM',
        arrival_time: 'Check-out 11:00 AM',
        duration_label: '3 Nights',
        origin_code: goa.airport_code,
        origin_city: 'Goa',
        dest_code: goa.airport_code,
        dest_city: 'Goa',
        seat_or_room: '2 Deluxe Rooms · Breakfast incl.',
        gate_or_terminal: 'Pay at Hotel / Prepaid',
        location_query: `${goa.stay_name}, ${goa.canonical_name}`,
        price_inr: 14400,
        notes: 'Free cancellation up to 24h prior. Carry valid Govt ID for all 4 guests.',
      },
      {
        id: `bk-transfer-${tripId}`,
        type: 'transfer',
        title: 'Airport Cab + 2x Activa 6G Rental',
        provider: 'GoaMiles Verified',
        pnr_or_ref: 'GM-30921',
        status: 'Scheduled',
        date_label: 'Day 1 Arrival',
        departure_time: '11:00 AM',
        arrival_time: 'Drop at Stay',
        duration_label: '35 mins',
        origin_code: goa.airport_code,
        origin_city: 'Goa',
        dest_code: 'STAY',
        dest_city: goa.stay_name,
        seat_or_room: '4-Seater + 2 Scooters',
        gate_or_terminal: 'Arrival Gate Pickup',
        location_query: `${goa.stay_name}, ${goa.canonical_name}`,
        price_inr: 2400,
        notes: 'Driving License required for two-wheelers. Take 360° video before pickup.',
      },
      {
        id: `bk-pass-${tripId}`,
        type: 'pass',
        title: 'Goa Top Spots Entry E-Pass',
        provider: 'State Tourism Portal',
        pnr_or_ref: 'PASS-GOA-2026',
        status: 'Active Pass',
        date_label: 'Day 2 · Morning',
        departure_time: '09:00 AM',
        arrival_time: 'Valid All Day',
        duration_label: 'Group of 4',
        origin_code: goa.airport_code,
        origin_city: 'Goa',
        dest_code: 'PASS',
        dest_city: 'Goa',
        seat_or_room: '4 Travelers Linked',
        gate_or_terminal: 'QR Gate Entry',
        location_query: 'Fort Aguada, Goa, India',
        price_inr: 550,
        notes: 'Keep downloaded offline QR + original Govt ID ready at checkpoint.',
      },
    ];

    for (const bk of seedBookings) {
      await db.execute(
        `INSERT INTO bookings
         (id, trip_id, type, title, provider, pnr_or_ref, status, date_label, departure_time,
          arrival_time, duration_label, origin_code, origin_city, dest_code, dest_city,
          seat_or_room, gate_or_terminal, location_query, price_inr, notes, is_user_added, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)`,
        [
          bk.id,
          tripId,
          bk.type,
          bk.title,
          bk.provider,
          bk.pnr_or_ref,
          bk.status,
          bk.date_label,
          bk.departure_time,
          bk.arrival_time,
          bk.duration_label,
          bk.origin_code,
          bk.origin_city,
          bk.dest_code,
          bk.dest_city,
          bk.seat_or_room,
          bk.gate_or_terminal,
          bk.location_query,
          bk.price_inr,
          bk.notes,
          now,
        ],
      );
    }
  }

  const waChatRow = await db.queryOne<{ cnt: number | string }>(
    'SELECT COUNT(*) AS cnt FROM whatsapp_ai_chats',
  );
  if (Number(waChatRow?.cnt ?? 0) === 0) {
    const seededUsers = await db.query<{
      id: string;
      name: string;
      email: string;
      whatsapp_phone: string;
      password_hash: string | null;
    }>(
      `SELECT r.id, r.name, r.email, r.whatsapp_phone, l.password_hash
       FROM user_registrations r
       LEFT JOIN user_logins l ON l.user_id = r.id
       WHERE r.id IN ('usr-utkarsh', 'usr-rohan')`,
    );

    const byId = new Map(seededUsers.map((u) => [u.id, u]));
    const utkarsh = byId.get('usr-utkarsh');
    const rohan = byId.get('usr-rohan');
    const now = new Date().toISOString();
    const chatDate = new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Asia/Kolkata',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(new Date());
    const chatTime = new Intl.DateTimeFormat('en-IN', {
      timeZone: 'Asia/Kolkata',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hour12: true,
    }).format(new Date());

    const seedChats = [
      utkarsh && {
        id: 'wachat-seed-1',
        user_id: utkarsh.id,
        user_name: utkarsh.name,
        user_email: utkarsh.email,
        password_hash: utkarsh.password_hash ?? '',
        whatsapp_number: utkarsh.whatsapp_phone,
        trip_id: goaTrip?.id ?? null,
        destination: 'Goa, India',
        event_type: 'SCAM_SHIELD',
        user_message: 'Goa scooter rental scam se kaise bache?',
        ai_reply:
          'Scooter Rental Deposit & Scratch Scam Shield: Ride start karne se pehle 360° scratch video banao aur original Aadhaar/Passport kabhi jama mat karo.',
      },
      rohan && {
        id: 'wachat-seed-2',
        user_id: rohan.id,
        user_name: rohan.name,
        user_email: rohan.email,
        password_hash: rohan.password_hash ?? '',
        whatsapp_number: rohan.whatsapp_phone,
        trip_id: goaTrip?.id ?? null,
        destination: 'Goa, India',
        event_type: 'WEATHER_ADVISORY',
        user_message: 'Goa me barish aaye toh Day 2 indoor plan kya hai?',
        ai_reply:
          'Indoor Backup: Fontainhas Art Walk & Panjim Heritage Cafe Hop (Confeitaria 31 de Janeiro + Panjim State Museum).',
      },
    ].filter(Boolean) as Array<{
      id: string;
      user_id: string;
      user_name: string;
      user_email: string;
      password_hash: string;
      whatsapp_number: string;
      trip_id: string | null;
      destination: string;
      event_type: string;
      user_message: string;
      ai_reply: string;
    }>;

    for (const chat of seedChats) {
      await db.execute(
        `INSERT INTO whatsapp_ai_chats
         (id, user_id, user_name, user_email, password_hash, whatsapp_number, trip_id, destination,
          event_type, user_message, ai_reply, delivery_status, chat_date, chat_time, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'SENT', ?, ?, ?)`,
        [
          chat.id,
          chat.user_id,
          chat.user_name,
          chat.user_email,
          chat.password_hash,
          chat.whatsapp_number,
          chat.trip_id,
          chat.destination,
          chat.event_type,
          chat.user_message,
          chat.ai_reply,
          chatDate,
          chatTime,
          now,
        ],
      );
    }
  }
}
