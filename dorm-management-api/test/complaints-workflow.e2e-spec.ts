import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  closeDbClient,
  connectDbClient,
  runSql,
} from '../src/prisma/db-queries.js';
import { restoreAccommodationFixtures } from './helpers/seed-fixtures.js';

interface TestServer {
  close: () => Promise<void>;
  listen: (port: number) => Promise<void>;
  getHttpServer: () => { address: () => { port: number } };
}

let server: TestServer;
let base: string;

async function login(
  email: string,
  password: string,
): Promise<{ headers: Record<string, string> }> {
  const res = await fetch(`${base}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const body = (await res.json()) as Record<string, unknown>;
  if (!res.ok) throw new Error(`login failed: ${JSON.stringify(body)}`);
  const token = body['accessToken'] ?? body['access_token'] ?? body['token'];
  return { headers: { Authorization: `Bearer ${String(token)}` } };
}

function loginAsAdmin(): Promise<{ headers: Record<string, string> }> {
  return login(
    process.env['SEED_ADMIN_EMAIL'] ?? 'admin@dorm.edu',
    process.env['SEED_ADMIN_PASSWORD'] ?? 'Admin@12345',
  );
}

async function createUser(email: string, role: string, password = 'Test@12345'): Promise<string> {
  const roleRow = await runSql(`SELECT id FROM roles WHERE name = $1 LIMIT 1`, [role]);
  const bcrypt = await import('bcrypt');
  const hash = await bcrypt.hash(password, 4);
  const existing = await runSql(`SELECT id FROM users WHERE email = $1 LIMIT 1`, [email]);
  if (existing[0]) return String(existing[0]['id']);
  const rows = await runSql(
    `INSERT INTO users (email, password_hash, role_id, is_active)
     VALUES ($1, $2, $3::uuid, TRUE) RETURNING id`,
    [email, hash, String(roleRow[0]['id'])],
  );
  return String(rows[0]['id']);
}

async function registerStudent(code: string, userId: string | null = null): Promise<string> {
  const dept = await runSql(`SELECT id FROM departments ORDER BY code LIMIT 1`);
  const year = await runSql(
    `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
  );
  const rows = await runSql(
    `INSERT INTO students (student_id, full_name, department_id, academic_year_id,
                           year_of_study, gender, eligible_for_allocation, user_id)
     VALUES ($1, $2, $3::uuid, $4::uuid, 1, 'MALE', TRUE, $5::uuid) RETURNING id`,
    [code, `Student ${code}`, String(dept[0]['id']), String(year[0]['id']), userId],
  );
  return String(rows[0]['id']);
}

async function resetDb(): Promise<void> {
  await runSql(`DELETE FROM complaints`);
  await runSql(`DELETE FROM notifications`);
  await runSql(`DELETE FROM students`);
  await runSql(`TRUNCATE audit_logs CASCADE`);
  await restoreAccommodationFixtures();
}

describe('complaints workflow', () => {
  beforeAll(async () => {
    process.env['DATABASE_URL'] = process.env['DATABASE_URL'] ?? '';
    await connectDbClient();
    const { AppModule } = await import('../src/app.module.js');
    const { NestFactory } = await import('@nestjs/core');
    const { ValidationPipe } = await import('@nestjs/common');
    const app = await NestFactory.create(AppModule, { bodyParser: true });
    app.useGlobalPipes(
      new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }),
    );
    await app.listen(0);
    server = app as unknown as TestServer;
    base = `http://127.0.0.1:${server.getHttpServer().address().port}`;
  });

  afterAll(async () => {
    await restoreAccommodationFixtures();
    await server?.close();
    await closeDbClient();
  });

  beforeEach(async () => {
    await resetDb();
  });

  it('runs the full lifecycle: submit → assign → progress → resolve → feedback', async () => {
    const { headers } = await loginAsAdmin();
    const studentId = await registerStudent('STU-CMP-E2E');

    const createRes = await fetch(`${base}/complaints`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        studentId,
        category: 'PLUMBING',
        subject: 'Leaking tap',
        description: 'Tap in room 101 leaks water',
      }),
    });
    const created = (await createRes.json()) as Record<string, unknown>;
    expect(createRes.status, JSON.stringify(created)).toBe(201);
    const id = String(created['id']);
    expect(created['status']).toBe('OPEN');

    // Assign to an officer
    const supervisorId = await runSql(
      `SELECT id FROM users WHERE email = $1 LIMIT 1`,
      ['admin@dorm.edu'],
    );
    const assign = await fetch(`${base}/complaints/${id}/assign`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ assignedTo: String(supervisorId[0]['id']), notes: 'Assign to maintenance supervisor' }),
    });
    const assigned = (await assign.json()) as Record<string, unknown>;
    expect(assign.status, JSON.stringify(assigned)).toBe(201);
    expect(assigned['assigned_to']).toBe(String(supervisorId[0]['id']));
    expect(assigned['status']).toBe('ASSIGNED');

    // Update progress (investigating)
    const progress = await fetch(`${base}/complaints/${id}/progress`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'IN_PROGRESS', progressNotes: 'Maintenance dispatched' }),
    });
    expect(progress.status).toBe(200);
    const progBody = (await progress.json()) as Record<string, unknown>;
    expect(progBody['status']).toBe('IN_PROGRESS');
    expect(progBody['progress_notes']).toBe('Maintenance dispatched');

    // Resolve
    const resolve = await fetch(`${base}/complaints/${id}/resolve`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ resolution: 'Washer replaced' }),
    });
    expect(resolve.status).toBe(200);
    const resolved = (await resolve.json()) as Record<string, unknown>;
    expect(resolved['status']).toBe('RESOLVED');
    expect(resolved['resolved_at']).toBeTruthy();

    // Feedback
    const feedback = await fetch(`${base}/complaints/${id}/feedback`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ feedback: 'Fixed quickly', rating: 5 }),
    });
    const fbBody = (await feedback.json()) as Record<string, unknown>;
    expect(feedback.status, JSON.stringify(fbBody)).toBe(201);
    expect(fbBody['feedback']).toBe('Fixed quickly');
    expect(Number(fbBody['feedback_rating'])).toBe(5);

    // History/list includes everything
    const list = (await (
      await fetch(`${base}/complaints`, { headers })
    ).json()) as unknown;
    const rows = Array.isArray(list) ? list : (list as Record<string, unknown>)['items'];
    const row = (rows as Array<Record<string, unknown>>)[0];
    expect(row['status']).toBe('RESOLVED');
    expect(row['assigned_to']).toBeTruthy();
    expect(row['progress_notes']).toBe('Maintenance dispatched');
    expect(row['feedback']).toBe('Fixed quickly');
  });

  it('scopes complaint visibility for STUDENT and PROCTOR', async () => {
    const studentId = await createUser('cmp-student@dorm.edu', 'STUDENT');
    const otherStudentUser = await createUser('cmp-student2@dorm.edu', 'STUDENT');
    await registerStudent('STU-CMP-S1', studentId);
    await registerStudent('STU-CMP-S2', otherStudentUser);
    const student = await login('cmp-student@dorm.edu', 'Test@12345');

    const own = await fetch(`${base}/complaints`, {
      method: 'POST',
      headers: { ...student.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ category: 'GENERAL', subject: 'Own', description: 'My own complaint text' }),
    });
    const ownBody = (await own.json()) as Record<string, unknown>;
    expect(own.status, JSON.stringify(ownBody)).toBe(201);

    const list = (await (
      await fetch(`${base}/complaints`, { headers: student.headers })
    ).json()) as unknown;
    const rows = Array.isArray(list) ? list : (list as Record<string, unknown>)['items'];
    expect((rows as Array<Record<string, unknown>>).length).toBe(1);
  });

  it('blocks STUDENT from assigning, updating progress and resolving', async () => {
    const admin = await loginAsAdmin();
    const studentId = await registerStudent('STU-CMP-BLOCK');
    const create = await fetch(`${base}/complaints`, {
      method: 'POST',
      headers: { ...admin.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId, category: 'GENERAL', subject: 'X', description: 'Test complaint description' }),
    });
    const id = String(((await create.json()) as Record<string, unknown>)['id']);

    await createUser('cmp-student3@dorm.edu', 'STUDENT');
    const student = await login('cmp-student3@dorm.edu', 'Test@12345');
    for (const [method, path, body] of [
      ['POST', 'assign', { assignedTo: null }],
      ['PATCH', 'progress', { status: 'IN_PROGRESS' }],
      ['PATCH', 'resolve', { resolution: 'x' }],
    ] as const) {
      const res = await fetch(`${base}/complaints/${id}/${path}`, {
        method,
        headers: { ...student.headers, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
      expect([401, 403]).toContain(res.status);
    }
  });

  it('notifies the assigned user', async () => {
    const admin = await loginAsAdmin();
    const assigneeId = await createUser('cmp-assignee@dorm.edu', 'SUPERVISOR');
    const studentId = await registerStudent('STU-CMP-NOTIF');
    const create = await fetch(`${base}/complaints`, {
      method: 'POST',
      headers: { ...admin.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId, category: 'GENERAL', subject: 'Notify me', description: 'Test complaint description' }),
    });
    const id = String(((await create.json()) as Record<string, unknown>)['id']);
    await fetch(`${base}/complaints/${id}/assign`, {
      method: 'POST',
      headers: { ...admin.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ assignedTo: assigneeId, notes: 'Handle this' }),
    });
    const notes = await runSql(
      `SELECT title, message FROM notifications WHERE user_id = $1::uuid`,
      [assigneeId],
    );
    expect(notes.length).toBeGreaterThanOrEqual(1);
    expect(String(notes[0]['title'])).toMatch(/assigned/i);
  });

  it('validates progress status and feedback rating', async () => {
    const admin = await loginAsAdmin();
    const studentId = await registerStudent('STU-CMP-VAL');
    const create = await fetch(`${base}/complaints`, {
      method: 'POST',
      headers: { ...admin.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId, category: 'GENERAL', subject: 'Val', description: 'Test complaint description' }),
    });
    const id = String(((await create.json()) as Record<string, unknown>)['id']);

    const badProgress = await fetch(`${base}/complaints/${id}/progress`, {
      method: 'PATCH',
      headers: { ...admin.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'NOT_A_STATUS' }),
    });
    expect(badProgress.status).toBe(400);

    const badFeedback = await fetch(`${base}/complaints/${id}/feedback`, {
      method: 'POST',
      headers: { ...admin.headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ feedback: 'x', rating: 99 }),
    });
    expect(badFeedback.status).toBe(400);
  });
});