import { matchDestinationProfile } from '../data/seedCatalog.ts';
import type { WeatherAdvisoryResult } from '../types.ts';

function classifyWeatherCondition(condition: string): {
  risk_level: 'LOW' | 'HIGH' | 'CRITICAL';
  risk_score: number;
  requires_replan: boolean;
} {
  const upper = condition.toUpperCase();
  if (/STORM|HEAVY_RAIN|LANDSLIDE|CYCLONE|FLOOD|THUNDERSTORM/.test(upper)) {
    return { risk_level: 'CRITICAL', risk_score: 92, requires_replan: true };
  }
  if (/RAIN|SHOWERS|FOG|HEATWAVE|CROWD_ALERT|SNOW/.test(upper)) {
    return { risk_level: 'HIGH', risk_score: 74, requires_replan: true };
  }
  return { risk_level: 'LOW', risk_score: 18, requires_replan: false };
}

function wmoCodeToCondition(code: number): string {
  if (code >= 95) return 'THUNDERSTORM';
  if (code >= 80 || (code >= 61 && code <= 67)) return 'HEAVY_RAIN';
  if (code >= 51 && code <= 57) return 'RAIN';
  if (code >= 71 && code <= 77) return 'SNOW';
  if (code >= 45 && code <= 48) return 'FOG';
  return 'CLEAR';
}

export class WeatherService {
  private readonly enableLiveWeather: boolean;

  constructor(enableLiveWeather = true) {
    this.enableLiveWeather = enableLiveWeather;
  }

  /**
   * OpenClaw Live Weather & Advisory Probe:
   * Queries Open-Meteo real-time forecast when enabled and reachable,
   * falling back seamlessly to curated catalog intelligence when offline or overridden.
   */
  async probeAdvisory(input: {
    destination: string;
    day_number?: number;
    weather_condition?: string;
  }): Promise<WeatherAdvisoryResult> {
    const profile = matchDestinationProfile(input.destination);
    const dayNumber = input.day_number ?? 1;
    const indoorAlt =
      profile?.indoor_fallback_title ?? `Indoor Heritage Museum & Local Cafe (${input.destination})`;

    // If caller explicitly injects a weather simulation condition (e.g., HEAVY_RAIN / STORM),
    // respect it deterministically so simulation/demo flows work reliably.
    if (input.weather_condition && input.weather_condition.toUpperCase() !== 'AUTO') {
      const condition = input.weather_condition.toUpperCase();
      const cls = classifyWeatherCondition(condition);
      return {
        destination: profile?.canonical_name ?? input.destination,
        day_number: dayNumber,
        condition,
        temperature_c: profile?.temperature_c ?? 24,
        risk_level: cls.risk_level,
        risk_score: cls.risk_score,
        requires_replan: cls.requires_replan,
        advisory: cls.requires_replan
          ? `${condition} detected for ${input.destination}. Outdoor spots should be swapped to indoor alternatives.`
          : `Weather outlook is clear for ${input.destination}. Outdoor activities are safe to proceed.`,
        indoor_alternative: indoorAlt,
        source: 'openclaw-catalog-fallback',
        checked_at: new Date().toISOString(),
      };
    }

    if (this.enableLiveWeather && profile) {
      try {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 3000);
        const url = `https://api.open-meteo.com/v1/forecast?latitude=${profile.lat}&longitude=${profile.lon}&current=temperature_2m,weather_code`;
        const res = await fetch(url, { signal: controller.signal });
        clearTimeout(timer);

        if (res.ok) {
          const json = (await res.json()) as {
            current?: { temperature_2m?: number; weather_code?: number };
          };
          const temp = Math.round(json.current?.temperature_2m ?? profile.temperature_c);
          const code = json.current?.weather_code ?? 0;
          const condition = wmoCodeToCondition(code);
          const cls = classifyWeatherCondition(condition);
          return {
            destination: profile.canonical_name,
            day_number: dayNumber,
            condition,
            temperature_c: temp,
            risk_level: cls.risk_level,
            risk_score: cls.risk_score,
            requires_replan: cls.requires_replan,
            advisory: cls.requires_replan
              ? `Live Open-Meteo alert (${condition}, ${temp}°C) for ${profile.canonical_name}. Auto-replan recommended.`
              : `Live Open-Meteo clear forecast (${temp}°C) for ${profile.canonical_name}.`,
            indoor_alternative: indoorAlt,
            source: 'open-meteo-live',
            checked_at: new Date().toISOString(),
          };
        }
      } catch {
        // Fall through cleanly to offline catalog fallback
      }
    }

    const fallbackCondition = 'CLEAR';
    const cls = classifyWeatherCondition(fallbackCondition);
    return {
      destination: profile?.canonical_name ?? input.destination,
      day_number: dayNumber,
      condition: fallbackCondition,
      temperature_c: profile?.temperature_c ?? 24,
      risk_level: cls.risk_level,
      risk_score: profile?.risk_score ?? cls.risk_score,
      requires_replan: false,
      advisory: `Baseline weather outlook normal (${profile?.weather_status ?? '24°C Clear'}).`,
      indoor_alternative: indoorAlt,
      source: 'openclaw-catalog-fallback',
      checked_at: new Date().toISOString(),
    };
  }
}
