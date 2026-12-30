import pg from 'pg';
import { db } from './db.js';

const { Pool } = pg;

export interface UserAuthRow {
  id: string;
  email: string;
  passwordHash: string;
  isActive: boolean;
  role: string;
  refreshTokenHash: string | null;
}

export type SqlRunner = (
  queryText: string,
  params?: unknown[],
) => Promise<Record<string, unknown>[]>;

let sharedPool: pg.Pool | null = null;

export function getPgPool(): pg.Pool {
  if (sharedPool) return sharedPool;

  const connectionString = process.env['DATABASE_URL'];
  if (!connectionString) {
    throw new Error('DATABASE_URL is not set in environment');
  }

  sharedPool = new Pool({ connectionString });
  return sharedPool;
}

export async function connectDbClient(): Promise<void> {
  const pool = getPgPool();
  await pool.query('SELECT 1');

  const client = db as unknown as {
    connect?: (opts: { pg?: pg.Pool }) => Promise<unknown>;
  };
  if (typeof client.connect === 'function') {
    try {
      await client.connect({ pg: pool });
    } catch {
      // Keep direct pg.Pool execution active even if ORM client binding differs
    }
  }
}

export async function closeDbClient(): Promise<void> {
  const client = db as unknown as { close?: () => Promise<void> };
  if (typeof client.close === 'function') {
    try {
      await client.close();
    } catch {
      // Ignore close errors if runtime was not bound
    }
  }
  if (sharedPool) {
    await sharedPool.end();
    sharedPool = null;
  }
}

export async function runSql(
  queryText: string,
  params: unknown[] = [],
): Promise<Record<string, unknown>[]> {
  const pool = getPgPool();
  const res = await pool.query(queryText, params);
  return (res.rows ?? []) as Record<string, unknown>[];
}

export async function runInTx<T>(fn: (txRun: SqlRunner) => Promise<T>): Promise<T> {
  const pool = getPgPool();
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    const txRun: SqlRunner = async (queryText: string, params: unknown[] = []) => {
      const res = await client.query(queryText, params);
      return (res.rows ?? []) as Record<string, unknown>[];
    };

    const result = await fn(txRun);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

export async function findUserAuthByEmail(email: string): Promise<UserAuthRow | null> {
  const rows = await runSql(
    `SELECT u.id, u.email, u.password_hash, u.is_active, u.refresh_token, r.name AS role
     FROM users u
     LEFT JOIN roles r ON r.id = u.role_id
     WHERE LOWER(u.email) = LOWER($1)
     LIMIT 1`,
    [email],
  );
  const row = rows[0];
  if (!row) return null;

  return {
    id: String(row['id']),
    email: String(row['email']),
    passwordHash: String(row['password_hash']),
    isActive: Boolean(row['is_active']),
    role: String(row['role'] ?? 'STUDENT'),
    refreshTokenHash: row['refresh_token'] ? String(row['refresh_token']) : null,
  };
}

export async function findUserAuthById(id: string): Promise<UserAuthRow | null> {
  const rows = await runSql(
    `SELECT u.id, u.email, u.password_hash, u.is_active, u.refresh_token, r.name AS role
     FROM users u
     LEFT JOIN roles r ON r.id = u.role_id
     WHERE u.id = $1
     LIMIT 1`,
    [id],
  );
  const row = rows[0];
  if (!row) return null;

  return {
    id: String(row['id']),
    email: String(row['email']),
    passwordHash: String(row['password_hash']),
    isActive: Boolean(row['is_active']),
    role: String(row['role'] ?? 'STUDENT'),
    refreshTokenHash: row['refresh_token'] ? String(row['refresh_token']) : null,
  };
}

export async function updateUserRefreshTokenHash(
  userId: string,
  tokenHash: string | null,
): Promise<void> {
  await runSql(
    `UPDATE users SET refresh_token = $1, updated_at = NOW() WHERE id = $2`,
    [tokenHash, userId],
  );
}
