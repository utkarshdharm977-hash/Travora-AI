import { Router } from 'express';
import { z } from 'zod';
import type { RagService } from '../services/ragService.ts';
import type { TripService } from '../services/tripService.ts';
import type { VoiceCallService } from '../services/voiceCallService.ts';
import type { WeatherService } from '../services/weatherService.ts';

const n8nAlertSchema = z.object({
  trip_id: z.string().optional(),
  event_type: z.string().min(2).default('WEATHER_CHECK'),
  destination: z.string().optional(),
  weather_condition: z.string().optional(),
  day_number: z.number().int().positive().optional(),
  risk_level: z.string().optional(),
  triggered_by: z.string().optional(),
  auto_replan: z.boolean().optional(),
  trigger_voice_call: z.boolean().optional(),
  user_id: z.string().optional(),
  user_name: z.string().optional(),
  phone_number: z.string().optional(),
});

const openClawProbeSchema = z.object({
  destination: z.string().min(2),
  day_number: z.number().int().positive().optional(),
  weather_condition: z.string().optional(),
});

const openClawScamItemSchema = z.object({
  id: z.string().optional(),
  destination: z.string().min(2),
  title: z.string().min(3),
  type: z.enum(['SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE']).default('SCAM_ALERT'),
  summary: z.string().min(5),
  action_advice: z.string().min(5),
  source_ref: z.string().min(3).default('openclaw/live-scam-intel'),
  tags: z.array(z.string()).default([]),
});

const openClawScamIngestSchema = z.union([
  openClawScamItemSchema,
  z.object({
    items: z.array(openClawScamItemSchema).min(1).max(25),
    source_agent: z.string().optional(),
  }),
]);

export function createWebhooksRouter(
  tripService: TripService,
  weatherService: WeatherService,
  n8nSecret = '',
  voiceCallService?: VoiceCallService,
  ragService?: RagService,
  openClawSecret = '',
): Router {
  const router = Router();

  router.post('/webhooks/n8n-alert', async (req, res, next) => {
    if (n8nSecret) {
      const provided = req.headers['x-n8n-secret'];
      if (provided !== n8nSecret) {
        res.status(401).json({ error: 'INVALID_WEBHOOK_SECRET' });
        return;
      }
    }

    const parsed = n8nAlertSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const data = parsed.data;
      const isSevereWeather =
        /STORM|HEAVY_RAIN|LANDSLIDE|CYCLONE|FLOOD|RAIN/i.test(data.weather_condition ?? '');
      const shouldReplan = Boolean(data.trip_id && (data.auto_replan ?? isSevereWeather));

      let replanResult = null;
      if (shouldReplan && data.trip_id && (await tripService.getTripById(data.trip_id))) {
        replanResult = await tripService.replanForWeather(data.trip_id, {
          weather_condition: data.weather_condition ?? 'HEAVY_RAIN',
          day_number: data.day_number,
        });
      }

      const alert = await tripService.recordN8nAlert({
        trip_id: data.trip_id ?? null,
        event_type: data.event_type,
        destination: data.destination ?? null,
        risk_level: data.risk_level ?? (isSevereWeather ? 'CRITICAL' : 'INFO'),
        payload: req.body as Record<string, unknown>,
        status: replanResult ? 'REPLANNED' : 'LOGGED',
      });

      let voiceCall = null;
      if (data.trigger_voice_call && voiceCallService) {
        const purpose = /SAFE|SOS|CHECKIN/i.test(data.event_type)
          ? 'SAFE_CHECKIN'
          : /SETTLE|EXPENSE|PAY/i.test(data.event_type)
            ? 'SETTLEMENT_REMINDER'
            : 'WEATHER_ALERT';
        voiceCall = await voiceCallService.triggerCall({
          trip_id: data.trip_id ?? null,
          user_id: data.user_id ?? null,
          user_name: data.user_name,
          phone_number: data.phone_number,
          call_purpose: purpose,
          preferred_channel: 'HYBRID_SIM_FIRST',
        });
      }

      res.status(200).json({
        status: 'received',
        alert,
        replanned: Boolean(replanResult),
        swapped_count: replanResult?.swapped_activities.length ?? 0,
        voice_call: voiceCall,
      });
    } catch (err) {
      next(err);
    }
  });

  router.get('/webhooks/alerts', async (_req, res, next) => {
    try {
      const alerts = await tripService.listAlerts(25);
      res.json({ count: alerts.length, alerts });
    } catch (err) {
      next(err);
    }
  });

  router.post('/openclaw/weather-advisory', async (req, res, next) => {
    const parsed = openClawProbeSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const advisory = await weatherService.probeAdvisory({
        destination: parsed.data.destination,
        day_number: parsed.data.day_number,
        weather_condition: parsed.data.weather_condition ?? 'AUTO',
      });
      res.json(advisory);
    } catch (err) {
      next(err);
    }
  });

  router.post('/openclaw/scam-ingest', async (req, res, next) => {
    const activeSecret = openClawSecret || n8nSecret;
    if (activeSecret) {
      const provided = req.headers['x-openclaw-secret'] ?? req.headers['x-n8n-secret'];
      if (provided !== activeSecret) {
        res.status(401).json({ error: 'INVALID_OPENCLAW_SECRET' });
        return;
      }
    }

    if (!ragService) {
      res.status(503).json({ error: 'RAG_SERVICE_UNAVAILABLE' });
      return;
    }

    const parsed = openClawScamIngestSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const items = 'items' in parsed.data ? parsed.data.items : [parsed.data];
      const ingested = [];
      for (const item of items) {
        const guide = await ragService.addGuide(item);
        ingested.push(guide);
      }

      await tripService.recordN8nAlert({
        trip_id: null,
        event_type: 'OPENCLAW_SCAM_INGEST',
        destination: ingested[0]?.destination ?? null,
        risk_level: 'INFO',
        payload: {
          source_agent: 'items' in parsed.data ? (parsed.data.source_agent ?? 'OpenClaw') : 'OpenClaw',
          count: ingested.length,
          titles: ingested.map((g) => g.title),
        },
        status: 'INGESTED',
      });

      res.status(201).json({
        status: 'ingested',
        source: 'openclaw',
        count: ingested.length,
        guides: ingested,
      });
    } catch (err) {
      next(err);
    }
  });

  return router;
}
