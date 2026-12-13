import express, { Router } from 'express';
import { z } from 'zod';
import type { VoiceCallService } from '../services/voiceCallService.ts';

const triggerCallSchema = z.object({
  trip_id: z.string().optional().nullable(),
  user_id: z.string().optional().nullable(),
  user_name: z.string().optional(),
  phone_number: z.string().optional(),
  call_purpose: z
    .enum([
      'WELCOME_ONBOARDING',
      'WEATHER_ALERT',
      'SAFE_CHECKIN',
      'SETTLEMENT_REMINDER',
      'CUSTOM',
    ])
    .optional(),
  preferred_channel: z
    .enum(['HYBRID_SIM_FIRST', 'SIM_ONLY', 'INTERNET_ONLY'])
    .optional(),
  language: z.string().optional(),
  custom_message: z.string().optional(),
  context: z.record(z.unknown()).optional(),
});

const turnSchema = z.object({
  user_message: z.string().min(1),
});

const hangupSchema = z.object({
  summary: z.string().optional(),
});

const recordingSchema = z.object({
  recording_url: z.string().url(),
  summary: z.string().optional(),
});

export function createCallsRouter(voiceCallService: VoiceCallService): Router {
  const router = Router();
  const twilioFormParser = express.urlencoded({ extended: false });

  router.get('/capabilities', (_req, res) => {
    res.json(voiceCallService.getCapabilities());
  });

  router.get('/', async (req, res, next) => {
    try {
      const limit = Number.parseInt(String(req.query.limit ?? '25'), 10);
      const calls = await voiceCallService.listCalls(
        Number.isFinite(limit) ? limit : 25,
      );
      res.json({ count: calls.length, calls });
    } catch (err) {
      next(err);
    }
  });

  router.get('/pending', async (req, res, next) => {
    try {
      const userId =
        typeof req.query.user_id === 'string' && req.query.user_id.trim()
          ? req.query.user_id.trim()
          : undefined;
      const calls = await voiceCallService.getPendingInAppCalls(userId);
      res.json({ count: calls.length, calls });
    } catch (err) {
      next(err);
    }
  });

  router.post('/trigger', async (req, res, next) => {
    const parsed = triggerCallSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res
        .status(400)
        .json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const call = await voiceCallService.triggerCall(parsed.data);
      const statusCode = call.status === 'FAILED' ? 502 : 201;
      res.status(statusCode).json({
        call,
        channel_used: call.active_channel,
        fallback_triggered: call.fallback_triggered,
        fallback_reason: call.fallback_reason,
      });
    } catch (err) {
      next(err);
    }
  });

  router.get('/:id', async (req, res, next) => {
    try {
      const call = await voiceCallService.getCallById(req.params.id);
      if (!call) {
        res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
        return;
      }
      res.json({ call });
    } catch (err) {
      next(err);
    }
  });

  router.post('/:id/accept', async (req, res, next) => {
    try {
      const call = await voiceCallService.acceptInAppCall(req.params.id);
      if (!call) {
        res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
        return;
      }
      res.json({ call });
    } catch (err) {
      next(err);
    }
  });

  router.post('/:id/decline', async (req, res, next) => {
    try {
      const call = await voiceCallService.declineInAppCall(req.params.id);
      if (!call) {
        res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
        return;
      }
      res.json({ call });
    } catch (err) {
      next(err);
    }
  });

  router.post('/:id/turn', async (req, res, next) => {
    const parsed = turnSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res
        .status(400)
        .json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const result = await voiceCallService.processConversationTurn(
        req.params.id,
        parsed.data.user_message,
      );
      res.json(result);
    } catch (err) {
      if (err instanceof Error && err.message === 'VOICE_CALL_NOT_FOUND') {
        res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
        return;
      }
      next(err);
    }
  });

  router.post('/:id/hangup', async (req, res, next) => {
    const parsed = hangupSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res
        .status(400)
        .json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const call = await voiceCallService.hangupCall(
        req.params.id,
        parsed.data.summary,
      );
      if (!call) {
        res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
        return;
      }
      res.json({ call });
    } catch (err) {
      next(err);
    }
  });

  router.post('/:id/recording', async (req, res, next) => {
    const parsed = recordingSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res
        .status(400)
        .json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const call = await voiceCallService.saveCallRecording(
        req.params.id,
        parsed.data.recording_url,
        parsed.data.summary,
      );
      if (!call) {
        res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
        return;
      }
      res.json({ ok: true, call });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/twilio-recording/:id',
    twilioFormParser,
    async (req, res, next) => {
      try {
        const rawUrl = String(req.body?.RecordingUrl ?? '').trim();
        if (!rawUrl) {
          res.status(400).json({ error: 'MISSING_RECORDING_URL' });
          return;
        }
        const finalUrl = rawUrl.endsWith('.mp3') || rawUrl.endsWith('.wav') ? rawUrl : `${rawUrl}.mp3`;
        const call = await voiceCallService.saveCallRecording(req.params.id, finalUrl);
        if (!call) {
          res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
          return;
        }
        res.json({ ok: true, call });
      } catch (err) {
        next(err);
      }
    },
  );

  router.post('/twiml/:id', twilioFormParser, async (req, res, next) => {
    try {
      const speechResult =
        typeof req.body?.SpeechResult === 'string'
          ? req.body.SpeechResult
          : undefined;
      const xml = await voiceCallService.buildTwimlForCall(
        req.params.id,
        speechResult,
      );
      res.type('application/xml').send(xml);
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/twilio-status/:id',
    twilioFormParser,
    async (req, res, next) => {
      try {
        const callStatus = String(req.body?.CallStatus ?? '');
        const errorCode = req.body?.ErrorCode
          ? String(req.body.ErrorCode)
          : undefined;
        const call = await voiceCallService.handleTwilioStatus(
          req.params.id,
          callStatus,
          errorCode,
        );
        if (!call) {
          res.status(404).json({ error: 'VOICE_CALL_NOT_FOUND' });
          return;
        }
        res.json({ ok: true, call });
      } catch (err) {
        next(err);
      }
    },
  );

  router.post('/bolna-webhook', async (req, res, next) => {
    try {
      const payload =
        req.body && typeof req.body === 'object'
          ? (req.body as Record<string, unknown>)
          : {};
      const call = await voiceCallService.handleBolnaWebhook(payload);
      res.json({ ok: true, matched: Boolean(call), call });
    } catch (err) {
      next(err);
    }
  });

  return router;
}
