import { Router } from 'express';
import { z } from 'zod';
import type { createAuthMiddleware } from '../middleware/auth.ts';
import type { RagService } from '../services/ragService.ts';
import type { GuideType } from '../types.ts';

const createGuideSchema = z.object({
  destination: z.string().min(2),
  title: z.string().min(3),
  type: z.enum(['SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE']),
  summary: z.string().min(5),
  action_advice: z.string().min(5),
  source_ref: z.string().min(3).default('rag/community_verified.md'),
  tags: z.array(z.string()).default([]),
});

const analyzeSchema = z.object({
  text: z.string().min(2),
  destination: z.string().optional(),
});

const askSchema = z.object({
  query: z.string().min(2),
  destination: z.string().optional(),
  type: z.enum(['SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE']).optional(),
});

export function createRagRouter(
  ragService: RagService,
  authMiddleware: ReturnType<typeof createAuthMiddleware>,
): Router {
  const router = Router();

  router.get('/tariffs', async (req, res, next) => {
    try {
      const destination = typeof req.query.destination === 'string' ? req.query.destination : undefined;
      const tariffs = ragService.getTariffsForDestination(destination);
      res.json({
        destination: destination ?? 'India',
        count: tariffs.length,
        tariffs,
      });
    } catch (err) {
      next(err);
    }
  });

  router.post('/analyze', async (req, res, next) => {
    const parsed = analyzeSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }
    try {
      const analysis = await ragService.analyzeThreat(parsed.data);
      res.json(analysis);
    } catch (err) {
      next(err);
    }
  });

  router.post('/ask', async (req, res, next) => {
    const parsed = askSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }
    try {
      const answer = await ragService.askGrounded(parsed.data);
      res.json(answer);
    } catch (err) {
      next(err);
    }
  });

  router.get('/insider-search', authMiddleware.requireAuth, async (req, res, next) => {
    try {
      const q = typeof req.query.q === 'string' ? req.query.q : undefined;
      const destination = typeof req.query.destination === 'string' ? req.query.destination : undefined;
      const rawType = typeof req.query.type === 'string' ? req.query.type.toUpperCase() : undefined;
      const validTypes: GuideType[] = ['SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE'];
      const type = rawType && validTypes.includes(rawType as GuideType) ? (rawType as GuideType) : undefined;
      const limit = typeof req.query.limit === 'string' ? Number.parseInt(req.query.limit, 10) : 8;

      const results = await ragService.search({
        query: q,
        destination,
        type,
        limit: Number.isFinite(limit) ? limit : 8,
      });

      res.json({
        query: q ?? '',
        destination: destination ?? null,
        count: results.length,
        results,
      });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/guides',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer'),
    async (req, res, next) => {
      const parsed = createGuideSchema.safeParse(req.body);
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }

      try {
        const guide = await ragService.addGuide(parsed.data);
        res.status(201).json({ guide });
      } catch (err) {
        next(err);
      }
    },
  );

  return router;
}
