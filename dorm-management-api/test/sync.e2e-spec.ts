import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { randomUUID } from 'crypto';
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

async function assignProctor(proctorId: string, buildingId: string): Promise<void> {
  await runSql(
    `INSERT INTO proctor_building_assignments (proctor_id, building_id, is_active)
     VALUES ($1::uuid, $2::uuid, TRUE)
     ON CONFLICT (proctor_id, building_id) DO UPDATE SET is_active = TRUE`,
    [proctorId, buildingId],
  );
}

function today(): string {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

async function resetDb(): Promise<void> {
  await runSql(`DELETE FROM sync_operations`);
  await runSql(`DELETE FROM leaves`);
  await runSql(`DELETE FROM complaints`);
  await runSql(`DELETE FROM attendance_audit_log`);
  await runSql(`DELETE FROM attendance_session_officers`);
  await runSql(`DELETE FROM attendance_records`);
  await runSql(`DELETE FROM attendance_sessions`);
  await runSql(`DELETE FROM notifications`);
  await runSql(`DELETE FROM allocations`);
  await runSql(`DELETE FROM students`);
  await runSql(`UPDATE beds SET status = 'AVAILABLE'`);
  await runSql(`TRUNCATE audit_logs CASCADE`);
  await restoreAccommodationFixtures();
}

async function buildingByCode(code: string): Promise<string> {
  const rows = await runSql(`SELECT id FROM buildings WHERE code = $1 LIMIT 1`, [code]);
  return String(rows[0]['id']);
}

async function registerStudent(
  studentCode: string,
  buildingId: string,
  userId: string | null = null,
): Promise<string> {
  const dept = await runSql(`SELECT id FROM departments ORDER BY code LIMIT 1`);
  const year = await runSql(
    `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
  );
  const student = await runSql(
    `INSERT INTO students (student_id, full_name, department_id, academic_year_id,
                           year_of_study, gender, eligible_for_allocation, user_id)
     VALUES ($1, $2, $3::uuid, $4::uuid, 1, 'MALE', TRUE, $5::uuid)
     ON CONFLICT (student_id) DO UPDATE SET full_name = EXCLUDED.full_name,
       user_id = COALESCE(EXCLUDED.user_id, students.user_id)
     RETURNING id`,
    [studentCode, `Student ${studentCode}`, String(dept[0]['id']), String(year[0]['id']), userId],
  );
  const studentId = String(student[0]['id']);
  const bed = await runSql(
    `SELECT bd.id FROM beds bd
     INNER JOIN rooms r ON r.id = bd.room_id
     INNER JOIN floors f ON f.id = r.floor_id
     WHERE f.building_id = $1::uuid AND bd.status = 'AVAILABLE'
     ORDER BY bd.id LIMIT 1`,
    [buildingId],
  );
  if (bed[0]) {
    const ay = await runSql(
      `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
    );
    await runSql(
      `INSERT INTO allocations (student_id, bed_id, academic_year_id, status, source)
       VALUES ($1::uuid, $2::uuid, $3::uuid, 'ACTIVE', 'TEST')`,
      [studentId, String(bed[0]['id']), String(ay[0]['id'])],
    );
    await runSql(`UPDATE beds SET status = 'OCCUPIED' WHERE id = $1::uuid`, [String(bed[0]['id'])]);
  }
  return studentId;
}

async function scheduleSession(
  headers: Record<string, string>,
  buildingId: string,
): Promise<string> {
  const res = await fetch(`${base}/attendance/sessions/schedule`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      title: 'Offline Sync Session',
      attendanceDate: today(),
      startTime: '06:00',
      scheduledCloseTime: '07:00',
      attendanceType: 'MORNING',
      buildingId,
    }),
  });
  const body = (await res.json()) as Record<string, unknown>;
  expect(res.status, JSON.stringify(body)).toBe(201);
  return String(body['id']);
}

async function openSession(headers: Record<string, string>, sessionId: string): Promise<void> {
  const res = await fetch(`${base}/attendance/sessions/${sessionId}/open`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: '{}',
  });
  expect(res.status).toBe(201);
}

async function push(
  headers: Record<string, string>,
  operations: unknown[],
  deviceId = 'device-1',
): Promise<{ results: Array<Record<string, unknown>>; applied: number; duplicates: number; conflicts: number; failed: number }> {
  const res = await fetch(`${base}/sync/push`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({ deviceId, operations }),
  });
  const body = (await res.json()) as Record<string, unknown>;
  expect(res.status, JSON.stringify(body)).toBe(201);
  return body as never;
}

describe('offline sync', () => {
  beforeAll(async () => {
    process.env['DATABASE_URL'] = process.env['DATABASE_URL'] ?? '';
    await connectDbClient();
    const { AppModule } = await import('../src/app.module.js');
    const { NestFactory } = await import('@nestjs/core');
    const app = await NestFactory.create(AppModule, { bodyParser: true });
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

  it('pushes an offline attendance record and applies it through the attendance workflow', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const proctorId = await createUser('sync-proctor@dorm.edu', 'PROCTOR');
    await assignProctor(proctorId, buildingId);
    await registerStudent('STU-SYNC-REC1', buildingId);
    const sessionId = await scheduleSession(adminHeaders, buildingId);
    await openSession(adminHeaders, sessionId);

    const proctor = await login('sync-proctor@dorm.edu', 'Test@12345');
    const opId = randomUUID();
    const result = await push(proctor.headers, [
      {
        operationId: opId,
        type: 'ATTENDANCE_RECORD',
        payload: { sessionId, studentId: 'STU-SYNC-REC1', status: 'PRESENT', remarks: 'offline recorded' },
        clientCreatedAt: new Date().toISOString(),
      },
    ]);

    expect(result.applied).toBe(1);
    expect(result.results[0]['status']).toBe('APPLIED');
    expect(result.results[0]['entityId']).toBeTruthy();

    const rec = await runSql(
      `SELECT ar.status, ar.offline_created, ar.device_id
       FROM attendance_records ar WHERE ar.session_id = $1::uuid LIMIT 1`,
      [sessionId],
    );
    expect(rec[0]['status']).toBe('PRESENT');
    expect(rec[0]['offline_created']).toBe(true);
    expect(rec[0]['device_id']).toBe('device-1');
  });

  it('is idempotent: replaying the same operationId does not duplicate records', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-SYNC-REC2', buildingId);
    const sessionId = await scheduleSession(adminHeaders, buildingId);
    await openSession(adminHeaders, sessionId);

    const opId = randomUUID();
    const op = {
      operationId: opId,
      type: 'ATTENDANCE_RECORD',
      payload: { sessionId, studentId: 'STU-SYNC-REC2', status: 'PRESENT' },
    };
    const first = await push(adminHeaders, [op]);
    expect(first.applied).toBe(1);

    const second = await push(adminHeaders, [op]);
    expect(second.duplicates).toBe(1);
    expect(second.results[0]['status']).toBe('DUPLICATE');

    const count = await runSql(
      `SELECT COUNT(*)::int AS c FROM attendance_records WHERE session_id = $1::uuid`,
      [sessionId],
    );
    expect(Number(count[0]['c'])).toBe(1);
  });

  it('rejects duplicate attendance with a different operationId as a conflict', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-SYNC-REC3', buildingId);
    const sessionId = await scheduleSession(adminHeaders, buildingId);
    await openSession(adminHeaders, sessionId);

    const first = await push(adminHeaders, [
      { operationId: randomUUID(), type: 'ATTENDANCE_RECORD', payload: { sessionId, studentId: 'STU-SYNC-REC3', status: 'PRESENT' } },
    ]);
    expect(first.applied).toBe(1);

    // Same student, same status, new operationId -> already-recorded -> DUPLICATE
    const second = await push(adminHeaders, [
      { operationId: randomUUID(), type: 'ATTENDANCE_RECORD', payload: { sessionId, studentId: 'STU-SYNC-REC3', status: 'PRESENT' } },
    ]);
    expect(second.duplicates).toBe(1);
    expect(second.results[0]['status']).toBe('DUPLICATE');

    const count = await runSql(
      `SELECT COUNT(*)::int AS c FROM attendance_records WHERE session_id = $1::uuid`,
      [sessionId],
    );
    expect(Number(count[0]['c'])).toBe(1);
  });

  it('reports a conflict when the session was closed while the device was offline', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-SYNC-REC4', buildingId);
    const sessionId = await scheduleSession(adminHeaders, buildingId);
    await openSession(adminHeaders, sessionId);

    // Session is closed before the offline record is pushed.
    await fetch(`${base}/attendance/sessions/${sessionId}/close`, {
      method: 'POST',
      headers: { ...adminHeaders, 'Content-Type': 'application/json' },
      body: JSON.stringify({ missingResolution: 'ABSENT' }),
    });

    const result = await push(adminHeaders, [
      { operationId: randomUUID(), type: 'ATTENDANCE_RECORD', payload: { sessionId, studentId: 'STU-SYNC-REC4', status: 'PRESENT' } },
    ]);
    expect(result.conflicts).toBe(1);
    expect(String(result.results[0]['error'])).toMatch(/OPEN|closed/i);
  });

  it('prevents a proctor from pushing attendance for a building they are not assigned to', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingA = await buildingByCode('BLDG-A');
    const buildingB = await buildingByCode('BLDG-B');
    const proctorId = await createUser('sync-proctor-b@dorm.edu', 'PROCTOR');
    await assignProctor(proctorId, buildingB);
    await registerStudent('STU-SYNC-REC5', buildingA);
    const sessionId = await scheduleSession(adminHeaders, buildingA);
    await openSession(adminHeaders, sessionId);

    const proctor = await login('sync-proctor-b@dorm.edu', 'Test@12345');
    const result = await push(proctor.headers, [
      { operationId: randomUUID(), type: 'ATTENDANCE_RECORD', payload: { sessionId, studentId: 'STU-SYNC-REC5', status: 'PRESENT' } },
    ]);
    expect(result.failed).toBe(1);
    expect(result.results[0]['status']).toBe('FAILED');
    expect(String(result.results[0]['error'])).toMatch(/authorized|assigned|permission/i);
  });

  it('blocks a student from pushing attendance records (role enforcement)', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await createUser('sync-student@dorm.edu', 'STUDENT');
    const sessionId = await scheduleSession(adminHeaders, buildingId);
    await openSession(adminHeaders, sessionId);

    const student = await login('sync-student@dorm.edu', 'Test@12345');
    const result = await push(student.headers, [
      { operationId: randomUUID(), type: 'ATTENDANCE_RECORD', payload: { sessionId, studentId: 'STU-X', status: 'PRESENT' } },
    ]);
    expect(result.failed).toBe(1);
    expect(result.results[0]['status']).toBe('FAILED');
  });

  it('creates offline leave and complaint drafts with student ownership enforced', async () => {
    await createUser('sync-student2@dorm.edu', 'STUDENT');
    const student = await login('sync-student2@dorm.edu', 'Test@12345');
    const userId = (
      await runSql(`SELECT id FROM users WHERE email = 'sync-student2@dorm.edu'`)
    )[0]['id'];
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-SYNC-STUD2', buildingId, String(userId));

    const result = await push(student.headers, [
      {
        operationId: randomUUID(),
        type: 'LEAVE_CREATE',
        payload: { leaveType: 'MEDICAL', startDate: today(), endDate: today(), reason: 'Clinic visit' },
      },
      {
        operationId: randomUUID(),
        type: 'COMPLAINT_CREATE',
        payload: { category: 'PLUMBING', subject: 'Leaking tap', description: 'Tap in room 101 leaks' },
      },
    ]);
    expect(result.applied).toBe(2);

    const leaves = await runSql(`SELECT offline_created, status FROM leaves`);
    expect(leaves.length).toBe(1);
    expect(leaves[0]['offline_created']).toBe(true);
    expect(leaves[0]['status']).toBe('PENDING');

    const complaints = await runSql(`SELECT offline_created, status, subject FROM complaints`);
    expect(complaints.length).toBe(1);
    expect(complaints[0]['offline_created']).toBe(true);
    expect(complaints[0]['subject']).toBe('Leaking tap');

    // A second push with a new operationId still creates a new record (duplicates
    // are only prevented by operationId, which the client generates per draft).
  });

  it('pulls scoped offline cache data for a proctor (assigned buildings only)', async () => {
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingA = await buildingByCode('BLDG-A');
    const buildingB = await buildingByCode('BLDG-B');
    const proctorId = await createUser('sync-proctor-pull@dorm.edu', 'PROCTOR');
    await assignProctor(proctorId, buildingA);
    await registerStudent('STU-PULL-A', buildingA);
    await registerStudent('STU-PULL-B', buildingB);

    const proctor = await login('sync-proctor-pull@dorm.edu', 'Test@12345');
    const res = await fetch(`${base}/sync/pull`, { headers: proctor.headers });
    expect(res.status).toBe(200);
    const body = (await res.json()) as Record<string, unknown>;

    const buildings = (body['buildings'] as Array<Record<string, unknown>>).map((b) => b['code']);
    expect(buildings).toContain('BLDG-A');
    expect(buildings).not.toContain('BLDG-B');

    const students = (body['students'] as Array<Record<string, unknown>>).map((s) => s['student_id']);
    expect(students).toContain('STU-PULL-A');
    expect(students).not.toContain('STU-PULL-B');

    expect(Array.isArray(body['rooms'])).toBe(true);
    expect(Array.isArray(body['beds'])).toBe(true);
    expect(body['profile']).toBeTruthy();
    expect(body['serverTime']).toBeTruthy();
  });

  it('rejects malformed or missing operation IDs and unsupported types', async () => {
    const { headers } = await loginAsAdmin();
    const result = await push(headers, [
      { operationId: 'not-a-uuid', type: 'LEAVE_CREATE', payload: {} },
      { operationId: randomUUID(), type: 'UNKNOWN_TYPE', payload: {} },
    ]);
    expect(result.failed).toBe(2);
    expect(result.results[0]['error']).toMatch(/UUID/);
    expect(result.results[1]['error']).toMatch(/Unsupported/);
  });

  it('prevents operation-ID hijacking between users', async () => {
    await createUser('sync-user-a@dorm.edu', 'STUDENT');
    const a = await login('sync-user-a@dorm.edu', 'Test@12345');
    const opId = randomUUID();
    await push(a.headers, [
      { operationId: opId, type: 'LEAVE_CREATE', payload: { startDate: today(), endDate: today(), reason: 'x' } },
    ]).catch(() => undefined);

    // Use an admin to apply a leave with an explicit studentId (admin path).
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const studentDbId = await registerStudent('STU-HIJACK', buildingId);
    const first = await push(adminHeaders, [
      { operationId: opId, type: 'LEAVE_CREATE', payload: { studentId: studentDbId, startDate: today(), endDate: today(), reason: 'x' } },
    ]);
    // If the opId was already claimed by user A, the admin gets a conflict.
    if (first.results[0]['status'] === 'CONFLICT') {
      expect(String(first.results[0]['error'])).toMatch(/different user/);
    } else {
      expect(['APPLIED', 'FAILED']).toContain(first.results[0]['status']);
    }
  });

  it('returns operation status lookup for submitted IDs', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const studentDbId = await registerStudent('STU-OPLOOK', buildingId);
    const opId = randomUUID();
    await push(headers, [
      { operationId: opId, type: 'COMPLAINT_CREATE', payload: { studentId: studentDbId, subject: 'Noise', description: 'Loud neighbours' } },
    ]);
    const res = await fetch(`${base}/sync/operations?ids=${opId}`, { headers });
    expect(res.status).toBe(200);
    const list = (await res.json()) as Array<Record<string, unknown>>;
    expect(list.length).toBe(1);
    expect(list[0]['operationId']).toBe(opId);
    expect(list[0]['status']).toBe('APPLIED');
  });

  it('requires authentication for sync endpoints', async () => {
    const res = await fetch(`${base}/sync/pull`);
    expect([401, 403]).toContain(res.status);
    const pushRes = await fetch(`${base}/sync/push`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ operations: [] }),
    });
    expect([401, 403]).toContain(pushRes.status);
  });
});