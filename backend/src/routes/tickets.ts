import { Router } from 'express';
import { z } from 'zod';
import { TicketLookupService } from '../services/ticketLookupService.ts';

const lookupSchema = z.object({
  type: z.enum(['flight', 'train', 'bus']),
  number: z.string().min(2).max(40),
});

export function createTicketsRouter(ticketLookupService = new TicketLookupService()): Router {
  const router = Router();

  router.post('/lookup', async (req, res, next) => {
    const parsed = lookupSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }
    try {
      const result = await ticketLookupService.lookup(parsed.data);
      res.json(result);
    } catch (err) {
      next(err);
    }
  });

  return router;
}
