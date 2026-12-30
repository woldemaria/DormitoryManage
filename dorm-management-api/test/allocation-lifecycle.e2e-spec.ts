import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { Buffer } from 'buffer';
import {
  closeDbClient,
  connectDbClient,
  runSql,
} from '../src/prisma/db-queries.js';
import { restoreAccommodationFixtures } from './helpers/seed-fixtures.js';

interface BedRef {
  bedId: string;
  roomId: string;
  buildingId: string;
}

let server: {
  close: () => Promise<void>;
  getHttpServer: () => { address: () => { port: number } };
};
let base: string;

function bufferOfCsv(rows: Array<Record<string, unknown>>): Buffer {
  const header = Object.keys(rows[0]);
  const lines = [header.join(',')];
  for (const row of rows) {
    lines.push(
      header
        .map((h) => {
          const s = row[h] == null ? '' : String(row[h]);
          return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
        })
        .join(','),
    );
  }
  return Buffer.from(lines.join('\n'));
}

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
  if (!res.ok)
    throw new Error(`login failed for ${email}: ${JSON.stringify(body)}`);
  const token = body['accessToken'] ?? body['access_token'] ?? body['token'];
  return { headers: { Authorization: `Bearer ${String(token)}` } };
}

async function registerStudent(input: {
  studentId: string;
  fullName: string;
  gender: 'MALE' | 'FEMALE';
  eligible?: boolean;
}): Promise<string> {
  const dept = await runSql(`SELECT id FROM departments ORDER BY code LIMIT 1`);
  const year = await runSql(
    `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
  );
  const rows = await runSql(
    `INSERT INTO students
       (student_id, full_name, department_id, academic_year_id, year_of_study, gender,
        eligible_for_allocation)
     VALUES ($1, $2, $3, $4, 1, $5, $6)
     RETURNING id`,
    [
      input.studentId,
      input.fullName,
      String(dept[0]['id']),
      String(year[0]['id']),
      input.gender,
      input.eligible ?? true,
    ],
  );
  return String(rows[0]['id']);
}

async function availableBeds(count: number): Promise<BedRef[]> {
  const rows = await runSql(
    `SELECT bd.id AS bed_id, r.id AS room_id, b.id AS building_id
     FROM beds bd
     INNER JOIN rooms r ON r.id = bd.room_id
     INNER JOIN floors f ON f.id = r.floor_id
     INNER JOIN buildings b ON b.id = f.building_id
     WHERE bd.status = 'AVAILABLE'
     ORDER BY b.code ASC, r.room_number ASC, bd.bed_number ASC
     LIMIT $1`,
    [count],
  );
  return rows.map((row) => ({
    bedId: String(row['bed_id']),
    roomId: String(row['room_id']),
    buildingId: String(row['building_id']),
  }));
}

async function resetDb(): Promise<void> {
  await runSql(`DELETE FROM transfer_requests`);
  await runSql(`DELETE FROM allocations`);
  await runSql(`DELETE FROM allocation_batches`);
  await runSql(`DELETE FROM students`);
  await runSql(`UPDATE beds SET status = 'AVAILABLE'`);
  await runSql(`UPDATE buildings SET gender = NULL, is_active = TRUE`);
  await runSql(`UPDATE rooms SET is_active = TRUE, gender_restriction = NULL`);
  await runSql(`TRUNCATE audit_logs CASCADE`);
}

describe('allocation lifecycle (manual, transfer, cancel, approvals, RBAC)', () => {
  beforeAll(async () => {
    process.env['DATABASE_URL'] = process.env['DATABASE_URL'] ?? '';
    await connectDbClient();
    await restoreAccommodationFixtures();
    const { AppModule } = await import('../src/app.module.js');
    const { NestFactory } = await import('@nestjs/core');
    server = await NestFactory.create(AppModule, { bodyParser: true });
    await server.listen(0);
    base = `http://127.0.0.1:${server.getHttpServer().address().port}`;
  });

  afterAll(async () => {
    await server?.close();
    await closeDbClient();
  });

  beforeEach(async () => {
    await resetDb();
  });

  it('manually allocates a student to a specific bed and updates bed status', async () => {
    const { headers } = await loginAsAdmin();
    const studentDbId = await registerStudent({
      studentId: 'STU-M001',
      fullName: 'Manual Student',
      gender: 'MALE',
    });
    const [bed] = await availableBeds(1);

    const res = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: studentDbId, bedId: bed.bedId }),
    });
    const body = (await res.json()) as Record<string, unknown>;
    expect(res.status, JSON.stringify(body)).toBe(201);
    expect(body['status']).toBe('ACTIVE');

    const bedRow = await runSql(`SELECT status FROM beds WHERE id = $1`, [
      bed.bedId,
    ]);
    expect(bedRow[0]['status']).toBe('OCCUPIED');

    // A second allocation for the same student must conflict.
    const other = await availableBeds(10);
    const secondBed = other.find((b: BedRef) => b.bedId !== bed.bedId);
    const dup = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: studentDbId, bedId: secondBed?.bedId }),
    });
    expect(dup.status).toBe(409);
  });

  it('refuses to allocate an occupied bed to another student', async () => {
    const { headers } = await loginAsAdmin();
    const s1 = await registerStudent({
      studentId: 'STU-M101',
      fullName: 'One',
      gender: 'MALE',
    });
    const s2 = await registerStudent({
      studentId: 'STU-M102',
      fullName: 'Two',
      gender: 'MALE',
    });
    const [bed] = await availableBeds(1);

    const first = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: s1, bedId: bed.bedId }),
    });
    expect(first.status).toBe(201);

    const second = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: s2, bedId: bed.bedId }),
    });
    expect(second.status).toBe(409);
  });

  it('refuses to allocate an ineligible student', async () => {
    const { headers } = await loginAsAdmin();
    const s = await registerStudent({
      studentId: 'STU-M201',
      fullName: 'Ineligible',
      gender: 'MALE',
      eligible: false,
    });
    const [bed] = await availableBeds(1);
    const res = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: s, bedId: bed.bedId }),
    });
    expect(res.status).toBe(400);
  });

  it('transfers a student atomically and preserves history', async () => {
    const { headers } = await loginAsAdmin();
    const student = await registerStudent({
      studentId: 'STU-T001',
      fullName: 'Transfer Me',
      gender: 'MALE',
    });
    const [first] = await availableBeds(1);
    const others = await availableBeds(50);
    const second = others.find((b) => b.bedId !== first.bedId);
    expect(second).toBeTruthy();

    const allocated = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: student, bedId: first.bedId }),
    });
    expect(allocated.status).toBe(201);

    const transfer = await fetch(`${base}/allocations/transfer`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        studentId: student,
        newBedId: second?.bedId,
        reason: 'Closer to classes',
      }),
    });
    const transferBody = (await transfer.json()) as Record<string, unknown>;
    expect(transfer.status, JSON.stringify(transferBody)).toBe(201);

    // Old bed freed, new bed occupied.
    const oldBed = await runSql(`SELECT status FROM beds WHERE id = $1`, [
      first.bedId,
    ]);
    const newBed = await runSql(`SELECT status FROM beds WHERE id = $1`, [
      second?.bedId,
    ]);
    expect(oldBed[0]['status']).toBe('AVAILABLE');
    expect(newBed[0]['status']).toBe('OCCUPIED');

    // History preserved: old allocation TRANSFERRED, exactly one ACTIVE.
    const rows = await runSql(
      `SELECT status, COUNT(*)::int AS c FROM allocations WHERE student_id = $1 GROUP BY status`,
      [student],
    );
    const statusMap = Object.fromEntries(
      rows.map((r) => [r['status'], r['c']]),
    );
    expect(statusMap['ACTIVE']).toBe(1);
    expect(statusMap['TRANSFERRED']).toBe(1);
  });

  it('cancels an allocation and frees the bed', async () => {
    const { headers } = await loginAsAdmin();
    const student = await registerStudent({
      studentId: 'STU-C101',
      fullName: 'Cancel Me',
      gender: 'MALE',
    });
    const [bed] = await availableBeds(1);
    const accepted = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: student, bedId: bed.bedId }),
    });
    expect(accepted.status).toBe(201);
    const allocation = (await accepted.json()) as { id: string };

    const cancel = await fetch(`${base}/allocations/${allocation.id}/cancel`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ reason: 'Withdrew' }),
    });
    expect(cancel.status).toBe(201);

    const bedRow = await runSql(`SELECT status FROM beds WHERE id = $1`, [
      bed.bedId,
    ]);
    expect(bedRow[0]['status']).toBe('AVAILABLE');
    const allocationRow = await runSql(
      `SELECT status FROM allocations WHERE id = $1`,
      [allocation.id],
    );
    expect(allocationRow[0]['status']).toBe('CANCELLED');
  });

  it('supports the request -> approve -> active workflow', async () => {
    const { headers } = await loginAsAdmin();
    const student = await registerStudent({
      studentId: 'STU-A001',
      fullName: 'Approve Me',
      gender: 'MALE',
    });
    const [bed] = await availableBeds(1);

    const request = await fetch(`${base}/allocations/request`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: student, bedId: bed.bedId }),
    });
    const requestBody = (await request.json()) as {
      id: string;
      status: string;
    };
    expect(request.status).toBe(201);
    expect(requestBody.status).toBe('PENDING');
    const reserved = await runSql(`SELECT status FROM beds WHERE id = $1`, [
      bed.bedId,
    ]);
    expect(reserved[0]['status']).toBe('RESERVED');

    const approve = await fetch(
      `${base}/allocations/${requestBody.id}/approve`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ reason: 'Approved by admin' }),
      },
    );
    expect(approve.status).toBe(201);
    const occupied = await runSql(`SELECT status FROM beds WHERE id = $1`, [
      bed.bedId,
    ]);
    expect(occupied[0]['status']).toBe('OCCUPIED');
    const alloc = await runSql(`SELECT status FROM allocations WHERE id = $1`, [
      requestBody.id,
    ]);
    expect(alloc[0]['status']).toBe('ACTIVE');
  });

  it('exposes the allocation policy engine settings and validates priorities', async () => {
    const { headers } = await loginAsAdmin();
    const current = await fetch(`${base}/allocations/settings/policy`, {
      headers,
    });
    expect(current.status).toBe(200);
    const policy = (await current.json()) as Record<string, unknown>;
    expect(policy['enforceGenderRestrictions']).toBe(true);
    expect(Array.isArray(policy['priorities'])).toBe(true);

    const update = await fetch(`${base}/allocations/settings/policy`, {
      method: 'PUT',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ packRooms: false }),
    });
    expect(update.status).toBe(200);
    const updated = (await update.json()) as Record<string, unknown>;
    expect(updated['packRooms']).toBe(false);
  });

  it('exposes available buildings, floors, rooms and beds', async () => {
    const { headers } = await loginAsAdmin();
    const buildings = await fetch(`${base}/allocations/available/buildings`, {
      headers,
    });
    expect(buildings.status).toBe(200);
    const buildingList = (await buildings.json()) as Array<
      Record<string, unknown>
    >;
    expect(buildingList.length).toBeGreaterThan(0);
    const buildingId = String(buildingList[0]['id']);

    const floors = await fetch(
      `${base}/allocations/available/floors?buildingId=${buildingId}`,
      { headers },
    );
    expect(floors.status).toBe(200);
    const rooms = await fetch(
      `${base}/allocations/available/rooms?buildingId=${buildingId}`,
      { headers },
    );
    const roomList = (await rooms.json()) as Array<Record<string, unknown>>;
    expect(roomList.length).toBeGreaterThan(0);
    const roomId = String(roomList[0]['id']);

    const beds = await fetch(
      `${base}/allocations/available/beds?roomId=${roomId}`,
      { headers },
    );
    expect(beds.status).toBe(200);
    const bedList = (await beds.json()) as Array<Record<string, unknown>>;
    for (const bed of bedList) expect(bed['status']).toBe('AVAILABLE');
  });

  it('blocks STUDENT role from administrative allocation operations', async () => {
    const studentUser = await runSql(
      `SELECT u.email FROM users u INNER JOIN roles r ON r.id = u.role_id WHERE r.name = 'STUDENT' LIMIT 1`,
    );
    if (!studentUser[0]) {
      // No seeded student user: create one deterministically.
    }
    // Use a token that is valid but has the wrong role by creating a user.
    const roleId = await runSql(
      `SELECT id FROM roles WHERE name = 'STUDENT' LIMIT 1`,
    );
    if (!roleId[0]) return;
    const bcrypt = await import('bcrypt');
    const hash = await bcrypt.hash('Student@12345', 4);
    await runSql(
      `INSERT INTO users (email, password_hash, role_id, is_active)
       VALUES ('rbac-student@dorm.edu', $1, $2, TRUE)
       ON CONFLICT (email) DO NOTHING`,
      [hash, String(roleId[0]['id'])],
    );
    const { headers } = await login('rbac-student@dorm.edu', 'Student@12345');

    const attempt = await fetch(`${base}/allocations/stats/dashboard`, {
      headers,
    });
    expect([401, 403]).toContain(attempt.status);

    const previewAttempt = await fetch(
      `${base}/allocations/import/preview/csv`,
      {
        method: 'POST',
        headers,
        body: (() => {
          const form = new FormData();
          form.append(
            'file',
            new Blob([new Uint8Array(bufferOfCsv([{ 'Student ID': 'X' }]))], {
              type: 'text/csv',
            }),
            'x.csv',
          );
          return form;
        })(),
      },
    );
    expect([401, 403]).toContain(previewAttempt.status);
  });

  it('records immutable audit log entries for allocation operations', async () => {
    const { headers } = await loginAsAdmin();
    const student = await registerStudent({
      studentId: 'STU-L001',
      fullName: 'Audit Me',
      gender: 'MALE',
    });
    const [bed] = await availableBeds(1);
    await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: student, bedId: bed.bedId }),
    });
    const logs = await runSql(
      `SELECT action, metadata FROM audit_logs WHERE action = 'ALLOCATION_CREATE' ORDER BY created_at DESC LIMIT 1`,
    );
    expect(logs[0]).toBeTruthy();
    const rawMeta = logs[0]['metadata'];
    const meta = (typeof rawMeta === 'string' ? JSON.parse(rawMeta) : rawMeta) as Record<string, unknown>;
    expect(meta['newBedId']).toBe(bed.bedId);

    // Audit rows are immutable: direct update must fail.
    await expect(
      runSql(
        `UPDATE audit_logs SET action = 'TAMPERED' WHERE action = 'ALLOCATION_CREATE'`,
      ),
    ).rejects.toThrow(/immutable/i);
  });
});

function loginAsAdmin(): Promise<{ headers: Record<string, string> }> {
  return login(
    process.env['SEED_ADMIN_EMAIL'] ?? 'admin@dorm.edu',
    process.env['SEED_ADMIN_PASSWORD'] ?? 'Admin@12345',
  );
}
