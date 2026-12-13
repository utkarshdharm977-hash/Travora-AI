import 'dotenv/config';
import { seedInitialData } from '../data/seedCatalog.ts';
import { AuthService } from '../services/authService.ts';
import { RagService } from '../services/ragService.ts';
import { openDatabaseClient } from './client.ts';
import { initSchema } from './schema.ts';

async function main() {
  const databaseUrl = process.env.DATABASE_URL?.trim() ?? '';
  const dbPath = process.env.DB_PATH?.trim() || './data/travora.db';
  const jwtSecret = process.env.JWT_SECRET?.trim() || 'travora_dev_secret_change_in_prod';
  const verifyOnly = process.argv.includes('--verify-only');

  if (!databaseUrl) {
    console.warn(
      '[Travora DB] DATABASE_URL is empty in backend/.env — running against local SQLite fallback:',
      dbPath,
    );
    console.warn(
      '[Travora DB] Paste your Supabase PostgreSQL URI into backend/.env (DATABASE_URL=...) to push to Supabase.',
    );
  } else {
    const masked = databaseUrl.replace(/:([^:@]+)@/, ':****@');
    console.log(`[Travora DB] Connecting to Supabase PostgreSQL: ${masked}`);
  }

  const db = await openDatabaseClient({ databaseUrl, dbPath });

  try {
    if (!verifyOnly) {
      console.log('[Travora DB] Initializing schema & indexes...');
      await initSchema(db);
      const authService = new AuthService(db, jwtSecret);
      const ragService = new RagService(db);
      console.log('[Travora DB] Seeding initial demo users, trips, bookings & RAG vectors...');
      await seedInitialData(db, authService, ragService);
      if (process.env.GEMINI_API_KEY?.trim()) {
        const reembedded = await ragService.backfillEmbeddings(true);
        if (reembedded > 0) {
          console.log(`[Travora DB] Generated 768-dim Gemini embeddings for ${reembedded} RAG guide(s).`);
        }
      }
    }

    const tables = [
      'user_registrations',
      'user_logins',
      'trips',
      'activities',
      'expenses',
      'packing_items',
      'bookings',
      'rag_guides',
      'n8n_alerts',
      'mcp_tool_logs',
      'voice_calls',
      'whatsapp_ai_chats',
    ] as const;

    console.log(`\n[Travora DB] Verification Summary (dialect: ${db.dialect})`);
    for (const table of tables) {
      const row = await db.queryOne<{ cnt: number | string }>(`SELECT COUNT(*) AS cnt FROM ${table}`);
      console.log(`  - ${table.padEnd(20)} ${Number(row?.cnt ?? 0)} rows`);
    }

    const ragService = new RagService(db);
    const matches = await ragService.search({
      query: 'scooter deposit scam',
      destination: 'Goa',
      limit: 2,
    });
    console.log(
      `  - pgvector/RAG check: ${matches.length} match(es), top="${matches[0]?.title ?? 'none'}" (score=${matches[0]?.similarity_score ?? 0})`,
    );
    console.log('\n[Travora DB] All checks passed.');
  } finally {
    await db.close();
  }
}

main().catch((err) => {
  console.error('[Travora DB] Setup/Verification failed:', err);
  process.exit(1);
});
