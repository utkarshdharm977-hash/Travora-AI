import { Router } from 'express';
import { z } from 'zod';
import type { createAuthMiddleware } from '../middleware/auth.ts';
import { MCP_TOOL_DEFINITIONS, type McpService } from '../services/mcpService.ts';

const executeSchema = z.object({
  tool: z.string().min(1),
  arguments: z.record(z.unknown()).default({}),
});

export function createMcpRouter(
  mcpService: McpService,
  authMiddleware: ReturnType<typeof createAuthMiddleware>,
): Router {
  const router = Router();

  router.get('/tools', authMiddleware.requireAuth, async (_req, res, next) => {
    try {
      const recentLogs = await mcpService.listLogs(10);
      res.json({
        count: MCP_TOOL_DEFINITIONS.length,
        tools: MCP_TOOL_DEFINITIONS.map((t) => ({
          name: t.name,
          description: t.description,
        })),
        recent_logs: recentLogs,
      });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/execute',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = executeSchema.safeParse(req.body);
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }

      try {
        const result = await mcpService.executeTool(parsed.data.tool, parsed.data.arguments);
        res.json({ tool: parsed.data.tool, status: 'ok', result });
      } catch (err) {
        if (err instanceof Error && err.message.startsWith('UNKNOWN_MCP_TOOL:')) {
          res.status(404).json({ error: 'UNKNOWN_MCP_TOOL', message: err.message });
          return;
        }
        if (err instanceof Error && err.message === 'TRIP_NOT_FOUND') {
          res.status(404).json({ error: 'TRIP_NOT_FOUND', message: 'Trip not found' });
          return;
        }
        if (err instanceof z.ZodError) {
          res.status(400).json({ error: 'TOOL_ARG_VALIDATION_ERROR', details: err.flatten() });
          return;
        }
        next(err);
      }
    },
  );

  return router;
}
