export interface TicketLookupInput {
  type: 'flight' | 'train' | 'bus';
  number: string;
}

export interface TicketLookupResponse {
  found: boolean;
  api_configured: boolean;
  mode: 'live_api' | 'no_api_key';
  message: string;
  ticket?: {
    title: string;
    provider: string;
    pnr: string;
    status: string;
    date_label: string;
    departure_time: string;
    arrival_time: string;
    duration: string;
    origin_code: string;
    origin_city: string;
    dest_code: string;
    dest_city: string;
    seat_or_coach: string;
    gate_or_terminal: string;
    source: string;
  };
}

export class TicketLookupService {
  private readonly aviationStackKey: string;
  private readonly rapidApiIrctcKey: string;

  constructor(options?: { aviationStackKey?: string; rapidApiIrctcKey?: string }) {
    this.aviationStackKey = options?.aviationStackKey ?? process.env.AVIATIONSTACK_API_KEY ?? '';
    this.rapidApiIrctcKey = options?.rapidApiIrctcKey ?? process.env.RAPIDAPI_IRCTC_KEY ?? '';
  }

  async lookup(input: TicketLookupInput): Promise<TicketLookupResponse> {
    const cleaned = input.number.trim().toUpperCase().replace(/\s+/g, '');
    if (!cleaned) {
      return {
        found: false,
        api_configured: false,
        mode: 'no_api_key',
        message: 'Ticket number or PNR is required.',
      };
    }

    if (input.type === 'flight' && this.aviationStackKey) {
      const flightIata = cleaned.replace(/-/g, '');
      try {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 5000);
        const url = `https://api.aviationstack.com/v1/flights?access_key=${encodeURIComponent(this.aviationStackKey)}&flight_iata=${encodeURIComponent(flightIata)}&limit=1`;
        const res = await fetch(url, { signal: controller.signal });
        clearTimeout(timer);

        if (res.ok) {
          const json = (await res.json()) as {
            data?: Array<{
              flight_status?: string;
              airline?: { name?: string; iata?: string };
              flight?: { iata?: string; number?: string };
              departure?: { iata?: string; airport?: string; scheduled?: string; terminal?: string; gate?: string };
              arrival?: { iata?: string; airport?: string; scheduled?: string };
            }>;
          };
          const first = json.data?.[0];
          if (first) {
            const airline = first.airline?.name ?? 'Airline';
            const flightCode = first.flight?.iata ?? flightIata;
            const depTime = first.departure?.scheduled?.slice(11, 16) ?? 'Scheduled';
            const arrTime = first.arrival?.scheduled?.slice(11, 16) ?? 'On Arrival';
            const depDate = first.departure?.scheduled?.slice(0, 10) ?? 'Upcoming';
            return {
              found: true,
              api_configured: true,
              mode: 'live_api',
              message: `Live flight status loaded for ${flightCode}`,
              ticket: {
                title: `${airline} ${flightCode}`,
                provider: airline,
                pnr: flightCode,
                status: (first.flight_status ?? 'scheduled').toUpperCase(),
                date_label: depDate,
                departure_time: depTime,
                arrival_time: arrTime,
                duration: 'Live Flight',
                origin_code: first.departure?.iata ?? 'ORG',
                origin_city: first.departure?.airport ?? 'Origin Airport',
                dest_code: first.arrival?.iata ?? 'DST',
                dest_city: first.arrival?.airport ?? 'Destination Airport',
                seat_or_coach: 'Check-in / Gate',
                gate_or_terminal: [
                  first.departure?.terminal ? `T${first.departure.terminal}` : '',
                  first.departure?.gate ? `Gate ${first.departure.gate}` : '',
                ]
                  .filter(Boolean)
                  .join(' · ') || 'Airport Terminal',
                source: 'AviationStack Live API',
              },
            };
          }
        }
      } catch {
        // Fall through cleanly
      }
    }

    if (input.type === 'train' && this.rapidApiIrctcKey && /^\d{10}$/.test(cleaned)) {
      try {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 5000);
        const url = `https://irctc1.p.rapidapi.com/api/v3/getPNRStatus?pnrNumber=${encodeURIComponent(cleaned)}`;
        const res = await fetch(url, {
          headers: {
            'x-rapidapi-key': this.rapidApiIrctcKey,
            'x-rapidapi-host': 'irctc1.p.rapidapi.com',
          },
          signal: controller.signal,
        });
        clearTimeout(timer);

        if (res.ok) {
          const json = (await res.json()) as {
            status?: boolean;
            data?: {
              TrainNo?: string;
              TrainName?: string;
              Doj?: string;
              From?: string;
              To?: string;
              Class?: string;
              DepartureTime?: string;
              ArrivalTime?: string;
              PassengerStatus?: Array<{ CurrentStatus?: string; Coach?: string; Berth?: string }>;
            };
          };
          const d = json.data;
          if (json.status && d) {
            const pax0 = d.PassengerStatus?.[0];
            return {
              found: true,
              api_configured: true,
              mode: 'live_api',
              message: `Live IRCTC PNR ${cleaned} fetched`,
              ticket: {
                title: `${d.TrainName ?? 'Train'} · ${d.TrainNo ?? ''}`.trim(),
                provider: 'IRCTC',
                pnr: cleaned,
                status: pax0?.CurrentStatus ?? 'Confirmed',
                date_label: d.Doj ?? 'Scheduled',
                departure_time: d.DepartureTime ?? 'Scheduled',
                arrival_time: d.ArrivalTime ?? 'On Arrival',
                duration: d.Class ?? 'Rail',
                origin_code: d.From ?? 'ORG',
                origin_city: d.From ?? 'Origin',
                dest_code: d.To ?? 'DST',
                dest_city: d.To ?? 'Destination',
                seat_or_coach: [pax0?.Coach, pax0?.Berth, d.Class].filter(Boolean).join(' · ') || 'Confirmed',
                gate_or_terminal: `Station · ${d.From ?? ''}`,
                source: 'IRCTC RapidAPI Live',
              },
            };
          }
        }
      } catch {
        // Fall through cleanly
      }
    }

    const hasRelevantKey =
      (input.type === 'flight' && Boolean(this.aviationStackKey)) ||
      (input.type === 'train' && Boolean(this.rapidApiIrctcKey));

    return {
      found: false,
      api_configured: hasRelevantKey,
      mode: hasRelevantKey ? 'live_api' : 'no_api_key',
      message: hasRelevantKey
        ? `No live record matched "${cleaned}". Complete details or scan the ticket QR.`
        : 'Live PNR/Flight API key not configured on backend. Use QR Scan, SMS Paste, or save to local Ticket Vault.',
    };
  }
}
