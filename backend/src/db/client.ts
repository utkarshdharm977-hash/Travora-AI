import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync, type SQLInputValue } from 'node:sqlite';
import { Pool } from 'pg';

export interface DbClient {
  readonly dialect: 'sqlite' | 'postgres';
  query<T extends Record<string, unknown>>(sql: string, params?: unknown[]): Promise<T[]>;
  queryOne<T extends Record<string, unknown>>(sql: string, params?: unknown[]): Promise<T | null>;
  execute(sql: string, params?: unknown[]): Promise<void>;
  execScript(sql: string): Promise<void>;
  close(): Promise<void>;
}

/**
 * Converts `?` positional placeholders to `$1, $2, ...` for PostgreSQL
 * while preserving `?` characters inside single-quoted string literals.
 */
export function convertPlaceholdersToPg(sql: string): string {
  let out = '';
  let index = 1;
  let inSingleQuote = false;

  for (let i = 0; i < sql.length; i++) {
    const ch = sql[i];
    if (ch === "'" && sql[i - 1] !== '\\') {
      inSingleQuote = !inSingleQuote;
      out += ch;
    } else if (ch === '?' && !inSingleQuote) {
      out += `$${index++}`;
    } else {
      out += ch;
    }
  }
  return out;
}

class SqliteDbClient implements DbClient {
  readonly dialect = 'sqlite' as const;
  private readonly db: DatabaseSync;

  constructor(dbPath: string) {
    if (dbPath !== ':memory:') {
      const dir = path.dirname(path.resolve(dbPath));
      fs.mkdirSync(dir, { recursive: true });
    }
    this.db = new DatabaseSync(dbPath);
    this.db.exec('PRAGMA journal_mode = WAL;');
    this.db.exec('PRAGMA foreign_keys = ON;');
  }

  async query<T extends Record<string, unknown>>(sql: string, params: unknown[] = []): Promise<T[]> {
    const stmt = this.db.prepare(sql);
    const rows = stmt.all(...(params as SQLInputValue[])) as unknown as T[];
    return rows;
  }

  async queryOne<T extends Record<string, unknown>>(
    sql: string,
    params: unknown[] = [],
  ): Promise<T | null> {
    const stmt = this.db.prepare(sql);
    const row = stmt.get(...(params as SQLInputValue[])) as unknown as T | undefined;
    return row ?? null;
  }

  async execute(sql: string, params: unknown[] = []): Promise<void> {
    const stmt = this.db.prepare(sql);
    stmt.run(...(params as SQLInputValue[]));
  }

  async execScript(sql: string): Promise<void> {
    this.db.exec(sql);
  }

  async close(): Promise<void> {
    this.db.close();
  }
}

class PostgresDbClient implements DbClient {
  readonly dialect = 'postgres' as const;
  private readonly pool: Pool;

  constructor(connectionString: string) {
    const isLocalhost =
      connectionString.includes('localhost') || connectionString.includes('127.0.0.1');
    this.pool = new Pool({
      connectionString,
      ssl: isLocalhost ? undefined : { rejectUnauthorized: false },
      keepAlive: true,
      idleTimeoutMillis: 20000,
      connectionTimeoutMillis: 10000,
      max: 10,
    });
    // Prevent idle Supabase socket drops (ECONNRESET) from crashing Node.js.
    this.pool.on('error', (err) => {
      console.warn('[Travora DB Pool Warning]', err.message);
    });
  }

  private async runWithRetry<T>(fn: () => Promise<T>): Promise<T> {
    try {
      return await fn();
    } catch (err) {
      const code = (err as { code?: string })?.code ?? '';
      const isTransient = ['ECONNRESET', 'ETIMEDOUT', 'ENOTFOUND', 'EAI_AGAIN', '57P01'].includes(
        code,
      );
      if (!isTransient) throw err;
      await new Promise((r) => setTimeout(r, 250));
      return fn();
    }
  }

  async query<T extends Record<string, unknown>>(sql: string, params: unknown[] = []): Promise<T[]> {
    const pgSql = convertPlaceholdersToPg(sql);
    const result = await this.runWithRetry(() => this.pool.query<T>(pgSql, params));
    return result.rows;
  }

  async queryOne<T extends Record<string, unknown>>(
    sql: string,
    params: unknown[] = [],
  ): Promise<T | null> {
    const rows = await this.query<T>(sql, params);
    return rows[0] ?? null;
  }

  async execute(sql: string, params: unknown[] = []): Promise<void> {
    const pgSql = convertPlaceholdersToPg(sql);
    await this.runWithRetry(() => this.pool.query(pgSql, params));
  }

  async execScript(sql: string): Promise<void> {
    await this.runWithRetry(() => this.pool.query(sql));
  }

  async close(): Promise<void> {
    await this.pool.end();
  }
}

export async function openDatabaseClient(options: {
  databaseUrl?: string;
  dbPath?: string;
}): Promise<DbClient> {
  const dbUrl = options.databaseUrl?.trim();
  if (dbUrl) {
    return new PostgresDbClient(dbUrl);
  }
  return new SqliteDbClient(options.dbPath ?? './data/travora.db');
}
