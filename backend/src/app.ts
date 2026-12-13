import * as Sentry from '@sentry/node';
import cors from 'cors';
import express, { type NextFunction, type Request, type Response } from 'express';
import { seedInitialData } from './data/seedCatalog.ts';
import { openDatabaseClient } from './db/client.ts';
import { initSchema } from './db/schema.ts';
import { createAuthMiddleware } from './middleware/auth.ts';
import { createAuthRouter } from './routes/auth.ts';
import { createAiRouter } from './routes/ai.ts';
import { createCallsRouter } from './routes/calls.ts';
import { createMcpRouter } from './routes/mcp.ts';
import { createRagRouter } from './routes/rag.ts';
import { createTicketsRouter } from './routes/tickets.ts';
import { createTripsRouter } from './routes/trips.ts';
import { createWebhooksRouter } from './routes/webhooks.ts';
import { createWhatsAppRouter } from './routes/whatsapp.ts';
import { AuthService } from './services/authService.ts';
import { EmailService, type EmailServiceConfig } from './services/emailService.ts';
import { MCP_TOOL_DEFINITIONS, McpService } from './services/mcpService.ts';
import { RagService } from './services/ragService.ts';
import { TripService } from './services/tripService.ts';
import { VoiceCallService, type TwilioVoiceConfig } from './services/voiceCallService.ts';
import { WeatherService } from './services/weatherService.ts';
import { WhatsAppChatService } from './services/whatsappChatService.ts';

export interface AppConfig {
  databaseUrl?: string;
  dbPath?: string;
  jwtSecret?: string;
  n8nWebhookSecret?: string;
  openClawWebhookSecret?: string;
  enableLiveWeather?: boolean;
  useLiveAi?: boolean;
  twilioConfig?: TwilioVoiceConfig;
  emailConfig?: EmailServiceConfig;
  nowFn?: () => number;
  fetchImpl?: typeof fetch;
}

export async function createApp(config: AppConfig = {}) {
  const databaseUrl = config.databaseUrl ?? process.env.DATABASE_URL ?? '';
  const dbPath = config.dbPath ?? process.env.DB_PATH ?? './data/travora.db';
  const jwtSecret = config.jwtSecret ?? process.env.JWT_SECRET ?? 'travora_dev_secret_change_in_prod';
  if (process.env.NODE_ENV === 'production' && jwtSecret === 'travora_dev_secret_change_in_prod') {
    throw new Error('JWT_SECRET must be set to a strong secret in production');
  }
  const n8nSecret = config.n8nWebhookSecret ?? process.env.N8N_WEBHOOK_SECRET ?? '';
  const openClawSecret = config.openClawWebhookSecret ?? process.env.OPENCLAW_WEBHOOK_SECRET ?? '';
  const enableLiveWeather =
    config.enableLiveWeather ?? (process.env.ENABLE_LIVE_WEATHER ?? 'true').toLowerCase() !== 'false';
  const useLiveAi =
    config.useLiveAi ??
    (config.dbPath !== ':memory:' &&
      !process.env.NODE_TEST_CONTEXT &&
      Boolean(process.env.GEMINI_API_KEY?.trim()));

  let db = await openDatabaseClient({ databaseUrl, dbPath });
  try {
    await initSchema(db);
  } catch (err) {
    if (databaseUrl.trim()) {
      console.warn(
        `[Travora DB] Could not connect to PostgreSQL (${(err as Error).message}). Falling back to local SQLite at ${dbPath}.`,
      );
      await db.close().catch(() => {});
      db = await openDatabaseClient({ databaseUrl: '', dbPath });
      await initSchema(db);
    } else {
      throw err;
    }
  }

  const emailService = new EmailService(config.emailConfig);
  const authService = new AuthService(db, jwtSecret, emailService, config.nowFn);
  const ragService = new RagService(db, {
    useLiveAi,
    fetchImpl: config.fetchImpl,
  });
  const weatherService = new WeatherService(enableLiveWeather);
  const tripService = new TripService(db, ragService, weatherService);
  const mcpService = new McpService(db, tripService, ragService);
  const whatsappChatService = new WhatsAppChatService(db, ragService, weatherService);
  const voiceCallService = new VoiceCallService(
    db,
    tripService,
    weatherService,
    config.twilioConfig,
    config.fetchImpl,
  );

  await seedInitialData(db, authService, ragService);

  const authMiddleware = createAuthMiddleware(authService);
  const app = express();

  const corsOriginsRaw = process.env.CORS_ORIGINS?.trim();
  const corsOrigins = corsOriginsRaw
    ? corsOriginsRaw.split(',').map((s) => s.trim()).filter(Boolean)
    : null;
  app.use(corsOrigins && corsOrigins.length > 0 ? cors({ origin: corsOrigins }) : cors());
  app.use(express.json({ limit: '1mb' }));

  app.get('/health', async (_req, res, next) => {
    try {
      const ragGuides = await ragService.countGuides();
      res.json({
        status: 'ok',
        service: 'travora-ai-backend',
        database: db.dialect === 'postgres' ? 'supabase-postgres-pgvector' : 'sqlite-local',
        rag_guides: ragGuides,
        mcp_tools: MCP_TOOL_DEFINITIONS.map((t) => t.name),
        live_weather_enabled: enableLiveWeather,
        voice_calling: voiceCallService.getCapabilities(),
        email_otp_channel: emailService.isSmtpConfigured ? 'SMTP' : 'DEV_CONSOLE',
        timestamp: new Date().toISOString(),
      });
    } catch (err) {
      next(err);
    }
  });

  app.use('/api/auth', createAuthRouter(authService, authMiddleware, voiceCallService));
  app.use('/api/ai', createAiRouter(ragService, weatherService));
  app.use('/api/calls', createCallsRouter(voiceCallService));
  app.use('/api/trips', createTripsRouter(tripService, authMiddleware));
  app.use('/api/rag', createRagRouter(ragService, authMiddleware));
  app.use('/api/tickets', createTicketsRouter());
  app.use('/api/mcp', createMcpRouter(mcpService, authMiddleware));
  app.use('/api/whatsapp', createWhatsAppRouter(whatsappChatService));
  app.use('/api', createWebhooksRouter(tripService, weatherService, n8nSecret, voiceCallService, ragService, openClawSecret));

  Sentry.setupExpressErrorHandler(app);

  app.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    console.error('[Travora Backend Error]', err);
    res.status(500).json({
      error: 'INTERNAL_SERVER_ERROR',
      message: err instanceof Error ? err.message : 'Unexpected server error',
    });
  });

  return {
    app,
    db,
    services: {
      authService,
      ragService,
      weatherService,
      tripService,
      mcpService,
      voiceCallService,
      whatsappChatService,
    },
  };
}
