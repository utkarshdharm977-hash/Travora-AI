import { Router } from 'express';
import { z } from 'zod';
import type { WhatsAppChatService } from '../services/whatsappChatService.ts';

const logChatSchema = z.object({
  user_id: z.string().optional(),
  user_name: z.string().optional(),
  user_email: z.string().email().optional(),
  whatsapp_number: z.string().min(6),
  trip_id: z.string().optional(),
  destination: z.string().optional(),
  event_type: z.string().optional(),
  user_message: z.string().min(1),
  ai_reply: z.string().min(1),
  delivery_status: z.string().optional(),
  chat_date: z.string().optional(),
  chat_time: z.string().optional(),
});

const chatTurnSchema = z.object({
  user_id: z.string().optional(),
  user_name: z.string().optional(),
  user_email: z.string().email().optional(),
  whatsapp_number: z.string().min(6),
  trip_id: z.string().optional(),
  destination: z.string().optional(),
  user_message: z.string().min(1),
});

export function createWhatsAppRouter(whatsappChatService: WhatsAppChatService): Router {
  const router = Router();

  router.post('/logs', async (req, res, next) => {
    const parsed = logChatSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const chat = await whatsappChatService.logChat(parsed.data);
      res.status(201).json({ status: 'logged', chat });
    } catch (err) {
      next(err);
    }
  });

  router.post('/chat', async (req, res, next) => {
    const parsed = chatTurnSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const chat = await whatsappChatService.generateAndLogAiReply(parsed.data);
      res.status(201).json({ status: 'replied_and_logged', chat });
    } catch (err) {
      next(err);
    }
  });

  router.get('/logs', async (req, res, next) => {
    try {
      const whatsapp_number =
        typeof req.query.whatsapp_number === 'string' ? req.query.whatsapp_number : undefined;
      const user_id = typeof req.query.user_id === 'string' ? req.query.user_id : undefined;
      const trip_id = typeof req.query.trip_id === 'string' ? req.query.trip_id : undefined;
      const limit = typeof req.query.limit === 'string' ? Number.parseInt(req.query.limit, 10) : 50;

      const chats = await whatsappChatService.listChats({
        whatsapp_number,
        user_id,
        trip_id,
        limit: Number.isFinite(limit) ? limit : 50,
      });

      res.json({ count: chats.length, chats });
    } catch (err) {
      next(err);
    }
  });

  return router;
}
