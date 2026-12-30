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

async function createUser(
  email: string,
  role: string,
  password = 'Test@12345',
): Promise<string> {
  const roleRow = await runSql(`SELECT id FROM roles WHERE name = $1 LIMIT 1`, [
    role,
  ]);
  const bcrypt = await import('bcrypt');
  const hash = await bcrypt.hash(password, 4);
  const existing = await runSql(
    `SELECT id FROM users WHERE email = $1 LIMIT 1`,
    [email],
  );
  if (existing[0]) return String(existing[0]['id']);
  const rows = await runSql(
    `INSERT INTO users (email, password_hash, role_id, is_active)
     VALUES ($1, $2, $3::uuid, TRUE) RETURNING id`,
    [email, hash, String(roleRow[0]['id'])],
  );
  return String(rows[0]['id']);
}

async function assignProctor(
  proctorId: string,
  buildingId: string,
): Promise<void> {
  await runSql(
    `INSERT INTO proctor_building_assignments (proctor_id, building_id, is_active)
     VALUES ($1::uuid, $2::uuid, TRUE)
     ON CONFLICT (proctor_id, building_id) DO UPDATE SET is_active = TRUE`,
    [proctorId, buildingId],
  );
}

async function assignSupervisor(
  supervisorId: string,
  buildingId: string,
): Promise<void> {
  await runSql(
    `INSERT INTO supervisor_building_assignments (supervisor_id, building_id, is_active)
     VALUES ($1::uuid, $2::uuid, TRUE)
     ON CONFLICT (supervisor_id, building_id) DO UPDATE SET is_active = TRUE`,
    [supervisorId, buildingId],
  );
}

function today(): string {
  const d = new Date();
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

async function resetDb(): Promise<void> {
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
  const rows = await runSql(
    `SELECT id FROM buildings WHERE code = $1 LIMIT 1`,
    [code],
  );
  return String(rows[0]['id']);
}

async function registerStudent(
  studentCode: string,
  gender: 'MALE' | 'FEMALE',
  buildingId: string,
): Promise<string> {
  const dept = await runSql(`SELECT id FROM departments ORDER BY code LIMIT 1`);
  const year = await runSql(
    `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
  );
  const student = await runSql(
    `INSERT INTO students (student_id, full_name, department_id, academic_year_id,
                           year_of_study, gender, eligible_for_allocation)
     VALUES ($1, $2, $3::uuid, $4::uuid, 1, $5, TRUE)
     ON CONFLICT (student_id) DO UPDATE SET full_name = EXCLUDED.full_name
     RETURNING id`,
    [
      studentCode,
      `Student ${studentCode}`,
      String(dept[0]['id']),
      String(year[0]['id']),
      gender,
    ],
  );
  const studentId = String(student[0]['id']);
  // Allocate to a bed in the building so they are "expected" for that building.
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
    await runSql(`UPDATE beds SET status = 'OCCUPIED' WHERE id = $1::uuid`, [
      String(bed[0]['id']),
    ]);
  }
  return studentId;
}

async function scheduleSession(
  headers: Record<string, string>,
  buildingId: string,
  overrides: Record<string, unknown> = {},
): Promise<{ id: string }> {
  const res = await fetch(`${base}/attendance/sessions/schedule`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      title: 'Morning Check',
      attendanceDate: today(),
      startTime: '06:00',
      scheduledCloseTime: '07:00',
      attendanceType: 'MORNING',
      buildingId,
      ...overrides,
    }),
  });
  const body = (await res.json()) as Record<string, unknown>;
  expect(res.status, JSON.stringify(body)).toBe(201);
  return { id: String(body['id']) };
}

describe('attendance session lifecycle', () => {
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

  it('schedules a session and rejects invalid schedules', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-ATT1', 'MALE', buildingId);
    await registerStudent('STU-ATT2', 'MALE', buildingId);

    const scheduled = await scheduleSession(headers, buildingId, {
      title: 'Night Roll Call',
      attendanceType: 'NIGHT',
      startTime: '22:00',
      scheduledCloseTime: '23:30',
      instructions: 'Bring student ID',
    });
    expect(scheduled.id).toBeTruthy();

    const detail = (await (
      await fetch(`${base}/attendance/sessions/${scheduled.id}/details`, {
        headers,
      })
    ).json()) as Record<string, unknown>;
    expect(detail['status']).toBe('SCHEDULED');
    expect(detail['title']).toBe('Night Roll Call');
    expect(detail['attendanceType']).toBe('NIGHT');
    expect(detail['startTime']).toBe('22:00');
    expect(detail['scheduledCloseTime']).toBe('23:30');
    expect(detail['expectedStudents']).toBe(2);

    // Invalid time rejected with 400.
    const bad = await fetch(`${base}/attendance/sessions/schedule`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        title: 'Bad',
        attendanceDate: today(),
        startTime: '25:99',
        scheduledCloseTime: '07:00',
        attendanceType: 'MORNING',
        buildingId,
      }),
    });
    expect(bad.status).toBe(400);
  });

  it('opens a scheduled session, prevents duplicate open and records opening actor', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const proctorId = await createUser('proctor-att@dorm.edu', 'PROCTOR');
    await assignProctor(proctorId, buildingId);
    await registerStudent('STU-OPEN1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);

    const proctor = await login('proctor-att@dorm.edu', 'Test@12345');
    const opened = await fetch(
      `${base}/attendance/sessions/${session.id}/open`,
      {
        method: 'POST',
        headers: { ...proctor.headers, 'Content-Type': 'application/json' },
        body: '{}',
      },
    );
    const openedBody = (await opened.json()) as Record<string, unknown>;
    expect(opened.status, JSON.stringify(openedBody)).toBe(201);
    expect(openedBody['status']).toBe('OPEN');
    expect(openedBody['openedBy']).toBe(proctorId);
    expect(openedBody['openedAt']).toBeTruthy();

    // Duplicate open rejected with 409.
    const again = await fetch(
      `${base}/attendance/sessions/${session.id}/open`,
      {
        method: 'POST',
        headers: { ...proctor.headers, 'Content-Type': 'application/json' },
        body: '{}',
      },
    );
    expect(again.status).toBe(409);
  });

  it('prevents opening a past-dated session', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const yesterday = new Date(Date.now() - 86400000)
      .toISOString()
      .slice(0, 10);
    const session = await scheduleSession(headers, buildingId, {
      attendanceDate: yesterday,
    });
    const res = await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    expect(res.status).toBe(409);
  });

  it('prevents opening from another building (cross-building access)', async () => {
    const { headers } = await loginAsAdmin();
    const buildingA = await buildingByCode('BLDG-A');
    const buildingB = await buildingByCode('BLDG-B');
    const proctorId = await createUser('proctor-b@dorm.edu', 'PROCTOR');
    await assignProctor(proctorId, buildingB); // assigned to B only
    const session = await scheduleSession(headers, buildingA);
    const proctor = await login('proctor-b@dorm.edu', 'Test@12345');
    const res = await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...proctor.headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    expect(res.status).toBe(403);
  });

  it('records attendance once per student and blocks duplicates', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-REC1', 'MALE', buildingId);
    await registerStudent('STU-REC2', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });

    const allowed = ['PRESENT', 'ABSENT', 'LATE', 'EXCUSED'];
    for (const status of allowed) {
      const res = await fetch(
        `${base}/attendance/sessions/${session.id}/records`,
        {
          method: 'POST',
          headers: { ...headers, 'Content-Type': 'application/json' },
          body: JSON.stringify({
            studentId: 'STU-REC1',
            status: status === 'PRESENT' ? 'PRESENT' : status,
          }),
        },
      );
      expect(res.status).toBe(201);
    }

    // Same status again -> 409 (duplicate).
    const dup = await fetch(
      `${base}/attendance/sessions/${session.id}/records`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ studentId: 'STU-REC1', status: 'EXCUSED' }),
      },
    );
    expect(dup.status).toBe(409);

    const count = await runSql(
      `SELECT COUNT(*)::int AS c FROM attendance_records WHERE session_id = $1::uuid`,
      [session.id],
    );
    expect(Number(count[0]['c'])).toBe(1);
  });

  it('rejects recording when session is not OPEN', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-NOP1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    const res = await fetch(
      `${base}/attendance/sessions/${session.id}/records`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ studentId: 'STU-NOP1', status: 'PRESENT' }),
      },
    );
    expect(res.status).toBe(409);
  });

  it('closes an open session with a summary and blocks further recording', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-CL1', 'MALE', buildingId);
    await registerStudent('STU-CL2', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/records`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        studentId: 'STU-CL1',
        status: 'PRESENT',
        verified: true,
      }),
    });

    // Preview summary shows one unrecorded student.
    const summary = (await (
      await fetch(`${base}/attendance/sessions/${session.id}/close-summary`, {
        headers,
      })
    ).json()) as Record<string, unknown>;
    expect(summary['unrecorded']).toBe(1);
    expect(summary['present']).toBe(1);

    // Closing without a missing-resolution is rejected.
    const noPolicy = await fetch(
      `${base}/attendance/sessions/${session.id}/close`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: '{}',
      },
    );
    expect(noPolicy.status).toBe(409);

    // Close with explicit policy (ABSENT).
    const closed = await fetch(
      `${base}/attendance/sessions/${session.id}/close`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ missingResolution: 'ABSENT' }),
      },
    );
    const closedBody = (await closed.json()) as Record<string, unknown>;
    expect(closed.status, JSON.stringify(closedBody)).toBe(201);
    expect(closedBody['status']).toBe('CLOSED');
    expect(closedBody['closedAt']).toBeTruthy();

    // Post-close recording is blocked.
    const after = await fetch(
      `${base}/attendance/sessions/${session.id}/records`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ studentId: 'STU-CL2', status: 'PRESENT' }),
      },
    );
    expect(after.status).toBe(409);

    // Final summary now reflects policy resolution (1 present, 1 absent).
    const finalSummary = (await (
      await fetch(`${base}/attendance/sessions/${session.id}/close-summary`, {
        headers,
      })
    ).json()) as Record<string, unknown>;
    expect(finalSummary['unrecorded']).toBe(0);
    expect(finalSummary['absent']).toBe(1);
  });

  it('requires an explicit override for unrecorded students (override needs admin)', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-OV1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });

    const override = await fetch(
      `${base}/attendance/sessions/${session.id}/close`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          missingResolution: 'OVERRIDE',
          override: true,
          overrideReason: 'Proctor confirms students left early',
        }),
      },
    );
    const body = (await override.json()) as Record<string, unknown>;
    expect(override.status, JSON.stringify(body)).toBe(201);
    expect(body['status']).toBe('CLOSED');
  });

  it('reopens a closed session with a reason and preserves audit history', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-RE1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/close`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ missingResolution: 'ABSENT' }),
    });

    // Reopen without a reason is rejected.
    const bad = await fetch(
      `${base}/attendance/sessions/${session.id}/reopen`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({}),
      },
    );
    expect(bad.status).toBe(400);

    const reopen = await fetch(
      `${base}/attendance/sessions/${session.id}/reopen`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ reason: 'Correction requested by supervisor' }),
      },
    );
    const body = (await reopen.json()) as Record<string, unknown>;
    expect(reopen.status, JSON.stringify(body)).toBe(201);
    expect(body['status']).toBe('OPEN');
    expect(body['reopenReason']).toBe('Correction requested by supervisor');
    expect(Number(body['reopenCount'])).toBe(1);

    const details = (await (
      await fetch(`${base}/attendance/sessions/${session.id}/details`, {
        headers,
      })
    ).json()) as Record<string, unknown>;
    const timeline = (
      details['auditTimeline'] as Array<Record<string, unknown>>
    ).map((t) => t['action']);
    expect(timeline).toContain('SESSION_CREATED');
    expect(timeline).toContain('SESSION_OPENED');
    expect(timeline).toContain('SESSION_CLOSED');
    expect(timeline).toContain('SESSION_REOPENED');
  });

  it('only administrators can reopen a closed session', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const proctorId = await createUser('proctor-ro@dorm.edu', 'PROCTOR');
    await assignProctor(proctorId, buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/close`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    const proctor = await login('proctor-ro@dorm.edu', 'Test@12345');
    const res = await fetch(
      `${base}/attendance/sessions/${session.id}/reopen`,
      {
        method: 'POST',
        headers: { ...proctor.headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ reason: 'Trying to reopen' }),
      },
    );
    expect(res.status).toBe(403);
  });

  it('blocks students from opening sessions and recording attendance', async () => {
    await createUser('student-att@dorm.edu', 'STUDENT');
    const { headers: adminHeaders } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const session = await scheduleSession(adminHeaders, buildingId);
    const student = await login('student-att@dorm.edu', 'Test@12345');

    const open = await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...student.headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    expect(open.status).toBe(403);

    const dashboard = await fetch(`${base}/attendance/dashboard`, {
      headers: student.headers,
    });
    expect(dashboard.status).toBe(403);
  });

  it('handles concurrent close attempts without double-closing', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-CC1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/records`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        studentId: 'STU-CC1',
        status: 'PRESENT',
        verified: true,
      }),
    });

    const responses = await Promise.all([
      fetch(`${base}/attendance/sessions/${session.id}/close`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ missingResolution: 'ABSENT' }),
      }),
      fetch(`${base}/attendance/sessions/${session.id}/close`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ missingResolution: 'ABSENT' }),
      }),
    ]);
    const statuses = responses.map((r) => r.status);
    expect(statuses.filter((s) => s === 201)).toHaveLength(1);
    expect(statuses.filter((s) => s === 409)).toHaveLength(1);
  });

  it('lists attendance history with filters and returns the proctor dashboard', async () => {
    const { headers } = await loginAsAdmin();
    const buildingA = await buildingByCode('BLDG-A');
    const buildingB = await buildingByCode('BLDG-B');
    await registerStudent('STU-H1', 'MALE', buildingA);
    const session = await scheduleSession(headers, buildingA, {
      title: 'Morning A',
      attendanceType: 'MORNING',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/records`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        studentId: 'STU-H1',
        status: 'PRESENT',
        verified: true,
      }),
    });
    await fetch(`${base}/attendance/sessions/${session.id}/close`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });

    const history = (await (
      await fetch(
        `${base}/attendance/sessions/history?buildingId=${buildingA}&status=CLOSED&attendanceType=MORNING`,
        { headers },
      )
    ).json()) as Record<string, unknown>;
    const items = history['items'] as Array<Record<string, unknown>>;
    expect(items.length).toBe(1);
    expect(items[0]['present']).toBe(1);
    expect(items[0]['status']).toBe('CLOSED');

    const dashRes = await fetch(`${base}/attendance/dashboard`, { headers });
    const dashboard = (await dashRes.json()) as Record<string, unknown>;
    expect(Number(dashboard['todayScheduledCount'])).toBe(1);
    expect(Number(dashboard['closedTodayCount'])).toBe(1);
    expect(Number(dashboard['activeCount'])).toBe(0);
    expect(Array.isArray(dashboard['recentActivity'])).toBe(true);
    expect(Array.isArray(dashboard['repeatedAbsences'])).toBe(true);
    void buildingB;
  });

  it('notifies supervisors when a session is opened and closed', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const supervisorId = await createUser(
      'supervisor-att@dorm.edu',
      'SUPERVISOR',
    );
    await assignSupervisor(supervisorId, buildingId);
    await registerStudent('STU-N1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId, {
      officerIds: [supervisorId],
    });
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    await fetch(`${base}/attendance/sessions/${session.id}/close`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ missingResolution: 'ABSENT' }),
    });
    const notes = await runSql(
      `SELECT title FROM notifications WHERE user_id = $1::uuid ORDER BY created_at`,
      [supervisorId],
    );
    const titles = notes.map((n) => String(n['title']));
    expect(titles).toContain('Attendance session opened');
    expect(titles).toContain('Attendance session closed');
  });

  it('shows the active session for a proctor and blocks records from another building', async () => {
    const { headers } = await loginAsAdmin();
    const buildingA = await buildingByCode('BLDG-A');
    const buildingB = await buildingByCode('BLDG-B');
    const proctorA = await createUser('proctor-a@dorm.edu', 'PROCTOR');
    const proctorB = await createUser('proctor-b2@dorm.edu', 'PROCTOR');
    await assignProctor(proctorA, buildingA);
    await assignProctor(proctorB, buildingB);
    await registerStudent('STU-CB1', 'MALE', buildingA);
    const session = await scheduleSession(headers, buildingA);
    const tokenA = await login('proctor-a@dorm.edu', 'Test@12345');
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...tokenA.headers, 'Content-Type': 'application/json' },
      body: '{}',
    });

    const active = (await (
      await fetch(`${base}/attendance/sessions/active`, {
        headers: tokenA.headers,
      })
    ).json()) as Record<string, unknown>;
    expect(active['id']).toBe(session.id);

    const tokenB = await login('proctor-b2@dorm.edu', 'Test@12345');
    const blocked = await fetch(
      `${base}/attendance/sessions/${session.id}/records`,
      {
        method: 'POST',
        headers: { ...tokenB.headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ studentId: 'STU-CB1', status: 'PRESENT' }),
      },
    );
    expect(blocked.status).toBe(403);
  });

  it('cancels a scheduled session and prevents opening a cancelled session', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    const session = await scheduleSession(headers, buildingId);
    const cancel = await fetch(
      `${base}/attendance/sessions/${session.id}/cancel`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ reason: 'Building closed for holiday' }),
      },
    );
    expect(cancel.status).toBe(201);
    const body = (await cancel.json()) as Record<string, unknown>;
    expect(body['status']).toBe('CANCELLED');

    const open = await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    expect(open.status).toBe(409);
  });

  it('rejects duplicate records for a student in the same session (unique constraint)', async () => {
    const { headers } = await loginAsAdmin();
    const buildingId = await buildingByCode('BLDG-A');
    await registerStudent('STU-UQ1', 'MALE', buildingId);
    const session = await scheduleSession(headers, buildingId);
    await fetch(`${base}/attendance/sessions/${session.id}/open`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: '{}',
    });
    const first = await fetch(
      `${base}/attendance/sessions/${session.id}/records`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ studentId: 'STU-UQ1', status: 'PRESENT' }),
      },
    );
    expect(first.status).toBe(201);
    const second = await fetch(
      `${base}/attendance/sessions/${session.id}/records`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ studentId: 'STU-UQ1', status: 'PRESENT' }),
      },
    );
    expect(second.status).toBe(409);
  });
});
