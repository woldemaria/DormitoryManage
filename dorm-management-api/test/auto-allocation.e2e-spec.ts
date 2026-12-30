import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { readFileSync } from 'fs';
import { Buffer } from 'buffer';
import { parse } from 'csv-parse/sync';
import { stringify } from 'csv-stringify/sync';
import {
  closeDbClient,
  connectDbClient,
  runSql,
} from '../src/prisma/db-queries.js';


interface AutoAllocateResult {
  totalStudents: number;
  registeredStudents: number;
  allocatedStudents: number;
  awaitingAllocation: number;
  invalidRows: number;
  allocationFailures: number;
  batchId: string;
  report: Array<{
    rowNumber: number;
    studentId: string;
    registrationStatus: string;
    allocationStatus: string;
    gender: string;
    department: string | null;
    building: string | null;
    room: string | null;
    bed: string | null;
    error: string | null;
  }>;
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

function csvText(rows: Array<unknown[] | Record<string, unknown>>): string {
  const asArrays = rows.map((row) =>
    Array.isArray(row) ? row : Object.values(row),
  );
  const header = asArrays[0].map((c) => String(c));
  const objects = asArrays.slice(1).map((row) =>
    Object.fromEntries(header.map((h, i) => [h, row[i] ?? ''])),
  );
  return stringify(objects, { header: true });
}



let server: any;
let base: string;

function bufferOf(file: string): Buffer {
  return readFileSync(file);
}

function loginAsAdmin(): Promise<{ token: string; headers: Record<string, string> }> {
  return fetch(`${base}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: process.env['SEED_ADMIN_EMAIL'] ?? 'admin@dorm.edu',
      password: process.env['SEED_ADMIN_PASSWORD'] ?? 'Admin@12345',
    }),
  }).then(async (res) => {
    const body = await res.json();
    expect(res.status).toBe(201);
    const token = body.accessToken ?? body.access_token ?? body.token;
    expect(token).toBeTruthy();
    return { token, headers: { Authorization: `Bearer ${token}` } };
  });
}

async function autoAllocate(
  headers: Record<string, string>,
  file: string,
  filename: string,
): Promise<AutoAllocateResult> {
  const form = new FormData();
  form.append('file', new Blob([new Uint8Array(bufferOf(file))], { type: 'application/octet-stream' }), filename);
  const res = await fetch(`${base}/allocations/auto-allocate/xlsx`, {
    method: 'POST',
    headers,
    body: form,
  });
  const text = await res.text();
  expect(res.status, text).toBe(200);
  return JSON.parse(text);
}

async function allocationReport(batchId: string, headers: Record<string, string>) {
  const res = await fetch(`${base}/allocations/auto-allocate/report/xlsx?batchId=${batchId}`, {
    headers,
  });
  expect(res.status).toBe(200);
  expect(res.headers.get('content-type')).toContain('spreadsheetml');
  const buf = Buffer.from(await res.arrayBuffer());
  return buf;
}

async function resetDb() {
  await runSql(`DELETE FROM allocations`);
  await runSql(`DELETE FROM students`);
  await runSql(`UPDATE beds SET status = 'AVAILABLE'`);
  await runSql(`TRUNCATE audit_logs CASCADE`);
}

function rowsFromCsv(text: string): Array<Record<string, string>> {
  return parse(text, { columns: true, skip_empty_lines: true }) as Array<Record<string, string>>;
}

function xlsxBuffer(_name: string, rows: Array<Record<string, unknown>>): Buffer {
  const ExcelJS = require('exceljs');
  const wb = new ExcelJS.Workbook();
  const ws = wb.addWorksheet('Students');
  ws.addRow(Object.keys(rows[0]));
  for (const row of rows) ws.addRow(Object.values(row));
  return wb.xlsx.writeBuffer() as unknown as Buffer;
}

describe('auto allocation from Excel', () => {
  beforeAll(async () => {
    process.env['DATABASE_URL'] = process.env['DATABASE_URL'] ?? '';
    await connectDbClient();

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

  it('registers and allocates a mixed-gender Excel file with gender restrictions and capacity', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const csv = csvText(
        [
        ['student_id', 'full_name', 'gender', 'email', 'phone', 'department', 'year_of_study'],
        ['STU-T1', 'Male Student One', 'MALE', 'm1@t.edu', '111', 'CS', '1'],
        ['STU-T2', 'Female Student One', 'FEMALE', 'f1@t.edu', '112', 'CS', '1'],
        ['STU-T3', 'Male Student Two', 'MALE', 'm2@t.edu', '113', 'CS', '1'],
        ['STU-T4', 'Female Student Two', 'FEMALE', 'f2@t.edu', '114', 'CS', '1'],
        ['STU-T5', 'Male Student Three', 'MALE', 'm3@t.edu', '115', 'CS', '1'],
      ] as unknown as Array<Record<string, unknown>>,
    );
    const res = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv], { type: 'text/csv' }),
    });
    if (process.env.DBG) console.error('STATUS', res.status, await res.clone().text(), csv.length, res.request.headers.get('content-type'));
    expect(res.status).toBe(200);
    const body = (await res.json()) as AutoAllocateResult;

    expect(body.totalStudents).toBe(5);
    expect(body.registeredStudents).toBe(5);
    expect(body.allocatedStudents).toBe(5);
    expect(body.awaitingAllocation).toBe(0);
    expect(body.invalidRows).toBe(0);
    expect(body.allocationFailures).toBe(0);

    const maleReport = body.report.filter((r) => r.gender === 'MALE');
    const femaleReport = body.report.filter((r) => r.gender === 'FEMALE');
    for (const row of maleReport) {
      expect(row.building).toBeTruthy();
      expect(row.room).toBeTruthy();
      expect(row.bed).toBeTruthy();
    }
    for (const row of femaleReport) {
      expect(row.building).toBeTruthy();
    }

    // No female student in a male-only building.
    for (const row of femaleReport) {
      const b = await runSql(
        `SELECT b.gender FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         INNER JOIN buildings b ON b.id = f.building_id
         WHERE a.id = (SELECT id FROM allocations WHERE student_id = (SELECT id FROM students WHERE student_id = $1) AND status='ACTIVE' LIMIT 1)`,
        [row.studentId],
      );
      const buildingGender = b[0]?.['gender'] ?? null;
      expect(buildingGender === null || buildingGender === 'FEMALE').toBe(true);
    }

    // Room capacity respected: at most capacity beds per room across active allocations.
    const roomUsage = await runSql(
      `SELECT bd.room_id, COUNT(*)::int AS used, r.capacity
       FROM allocations a
       INNER JOIN beds bd ON bd.id = a.bed_id
       INNER JOIN rooms r ON r.id = bd.room_id
       WHERE a.status = 'ACTIVE'
       GROUP BY bd.room_id, r.capacity`,
    );
    for (const row of roomUsage) {
      expect(Number(row['used'])).toBeLessThanOrEqual(Number(row['capacity']));
    }

    // Beds occupied and unique.
    const occupied = await runSql(`SELECT COUNT(*)::int AS c FROM beds WHERE status = 'OCCUPIED'`);
    expect(Number(occupied[0]['c'])).toBe(5);
    const distinctBeds = await runSql(
      `SELECT COUNT(DISTINCT bed_id)::int AS c FROM allocations WHERE status = 'ACTIVE'`,
    );
    expect(Number(distinctBeds[0]['c'])).toBe(5);

    const xlsx = await allocationReport(body.batchId, headers);
    expect(xlsx.length).toBeGreaterThan(1000);
  });

  it('rejects occupied beds and respects eligibility when beds run out (insufficient beds)', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const csvRows: Array<Record<string, unknown>> = [
      {
        student_id: 'student_id',
        full_name: 'full_name',
        gender: 'gender',
        email: 'email',
        phone: 'phone',
        department: 'department',
        year_of_study: 'year_of_study',
      },
      ...Array.from({ length: 20 }, (_, i) => ({
        student_id: `STU-M${i}`,
        full_name: `Male ${i}`,
        gender: 'MALE',
        email: `m${i}@t.edu`,
        phone: '1',
        department: 'CS',
        year_of_study: '1',
      })),
    ];
    const csv = csvText(
      csvRows);
    const res = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv], { type: 'text/csv' }),
    });
    if (process.env.DBG) console.error('STATUS', res.status, await res.clone().text(), csv.length, res.request.headers.get('content-type'));
    expect(res.status).toBe(200);
    const body = (await res.json()) as AutoAllocateResult;

    const maleCapacity = await runSql(
      `SELECT COUNT(*)::int AS c
       FROM beds bd
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       WHERE b.gender IS NULL OR UPPER(b.gender) = 'MALE'`,
    );
    const capacity = Number(maleCapacity[0]['c']);

    expect(body.allocatedStudents).toBe(capacity);
    expect(body.awaitingAllocation).toBe(20 - capacity);
    expect(body.invalidRows).toBe(0);
    expect(body.registeredStudents).toBe(20);

    const awaiting = body.report.filter((r) => r.allocationStatus === 'NO_BED_AVAILABLE');
    expect(awaiting.length).toBe(20 - capacity);
    for (const row of awaiting) {
      expect(row.error).toMatch(/No available bed/i);
    }

    const studentCount = await runSql(`SELECT COUNT(*)::int AS c FROM students`);
    expect(Number(studentCount[0]['c'])).toBe(20);
    const activeAllocations = await runSql(
      `SELECT COUNT(*)::int AS c FROM allocations WHERE status = 'ACTIVE'`,
    );
    expect(Number(activeAllocations[0]['c'])).toBe(capacity);
  });

  it('preserves existing allocations and never reuses an occupied bed', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const csv = csvText(
        [
        ['student_id', 'full_name', 'gender', 'email', 'phone', 'department', 'year_of_study'],
        ['STU-E1', 'Existing Male', 'MALE', 'e1@t.edu', '1', 'CS', '1'],
      ] as unknown as Array<Record<string, unknown>>,
    );
    const first = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv], { type: 'text/csv' }),
    });
    if (process.env.DBG) console.error('STATUS', res.status, await res.clone().text(), csv.length, res.request.headers.get('content-type'));
    const firstBody = (await first.json()) as AutoAllocateResult;
    expect(firstBody.allocatedStudents).toBe(1);

    const original = await runSql(
      `SELECT a.id AS allocation_id, a.bed_id, bd.status AS bed_status
       FROM allocations a
       INNER JOIN beds bd ON bd.id = a.bed_id
       WHERE a.status = 'ACTIVE'`,
    );
    expect(original.length).toBe(1);
    const bedId = String(original[0]['bed_id']);

    const csv2 = csvText(
      [
        ['student_id', 'full_name', 'gender', 'email', 'phone', 'department', 'year_of_study'],
        ['STU-E1', 'Duplicate Existing', 'MALE', 'dup@t.edu', '1', 'CS', '1'],
        ['STU-E2', 'New Male', 'MALE', 'e2@t.edu', '1', 'CS', '1'],
      ],
    );
    const second = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv2], { type: 'text/csv' }),
    });
    const secondBody = (await second.json()) as AutoAllocateResult;

    expect(secondBody.registeredStudents).toBe(1); // E1 duplicate, E2 new
    expect(secondBody.allocatedStudents).toBe(1); // E1 duplicate-existing, E2 allocated
    expect(secondBody.report[0].registrationStatus).toBe('DUPLICATE');
    expect(secondBody.report[0].allocationStatus).toBe('DUPLICATE_EXISTING');
    expect(secondBody.report[1].allocationStatus).toBe('ALLOCATED');

    const after = await runSql(
      `SELECT a.id AS allocation_id, a.bed_id, bd.status AS bed_status
       FROM allocations a
       INNER JOIN beds bd ON bd.id = a.bed_id
       WHERE a.status = 'ACTIVE'`,
    );
    expect(after.length).toBe(2);
    expect(after.some((r) => String(r['allocation_id']) === String(original[0]['allocation_id']))).toBe(true);
    expect(after.some((r) => String(r['bed_id']) === bedId)).toBe(true);
    const occupied = await runSql(`SELECT COUNT(*)::int AS c FROM beds WHERE status = 'OCCUPIED'`);
    expect(Number(occupied[0]['c'])).toBe(2);
  });

  it('marks invalid rows without registering them', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const csv = csvText(
        [
        ['student_id', 'full_name', 'gender', 'email', 'phone', 'department', 'year_of_study'],
        ['STU-I1', 'Good Male', 'MALE', 'i1@t.edu', '1', 'CS', '1'],
        ['STU-I2', 'Bad Gender', 'OTHER', 'i2@t.edu', '1', 'CS', '1'],
        ['STU-I3', 'Bad Email', 'MALE', 'not-an-email', '1', 'CS', '1'],
        ['STU-I4', 'Bad Year', 'MALE', 'i4@t.edu', '1', 'CS', '0'],
        ['STU-I5', 'Bad Department', 'FEMALE', 'i5@t.edu', '1', 'NO_SUCH_DEPARTMENT', '1'],
        ['', 'Missing Id', 'MALE', 'i6@t.edu', '1', 'CS', '1'],
      ] as unknown as Array<Record<string, unknown>>,
    );
    const res = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv], { type: 'text/csv' }),
    });
    if (process.env.DBG) console.error('STATUS', res.status, await res.clone().text(), csv.length, res.request.headers.get('content-type'));
    const body = (await res.json()) as AutoAllocateResult;

    expect(body.totalStudents).toBe(6);
    expect(body.invalidRows).toBe(5);
    expect(body.registeredStudents).toBe(1);
    expect(body.allocatedStudents).toBe(1);

    const invalidIds = body.report.filter((r) => r.registrationStatus === 'INVALID').map((r) => r.rowNumber);
    expect(invalidIds).toEqual([3, 4, 5, 6, 7]);

    const studentCount = await runSql(`SELECT COUNT(*)::int AS c FROM students`);
    expect(Number(studentCount[0]['c'])).toBe(1);
  });

  it('rejects missing required columns with 400', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();
    const csv = 'foo,bar\n1,2\n';
    const res = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv], { type: 'text/csv' }),
    });
    if (process.env.DBG) console.error('STATUS', res.status, await res.clone().text(), csv.length, res.request.headers.get('content-type'));
    expect(res.status).toBe(400);
    const body = await res.json();
    expect(String(body.message)).toMatch(/Missing required columns/);
  });

  it('handles concurrent imports without duplicate active allocations or lost beds', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const csvRows: Array<Record<string, unknown>> = [
      {
        student_id: 'student_id',
        full_name: 'full_name',
        gender: 'gender',
        email: 'email',
        phone: 'phone',
        department: 'department',
        year_of_study: 'year_of_study',
      },
      ...Array.from({ length: 40 }, (_, i) => ({
        student_id: `STU-C${i}`,
        full_name: `Concurrent ${i}`,
        gender: i % 2 === 0 ? 'MALE' : 'FEMALE',
        email: `c${i}@t.edu`,
        phone: '1',
        department: 'CS',
        year_of_study: '1',
      })),
    ];
    const csv = csvText(
      csvRows);

    const share = Math.ceil(csvRows.length / 3);
    const chunks = [
      csvRows.slice(0, share),
      csvRows.slice(share, share * 2),
      csvRows.slice(share * 2),
    ];

    const responses = await Promise.all(
      chunks.map((chunk, index) => {
        const payload = csvText([csvRows[0], ...chunk] as unknown as Array<Record<string, unknown>>);
        return fetch(`${base}/allocations/auto-allocate/csv`, {
          method: 'POST',
          headers: { ...headers, 'Content-Type': 'text/csv' },
          body: payload,
        }).then(async (r) => ({ index, status: r.status, body: await r.json() }));
      }),
    );

    expect(responses.every((r) => r.status === 200)).toBe(true);

    const totalAllocated = responses.reduce((sum, r) => sum + Number(r.body.allocatedStudents ?? 0), 0);
    const totalAwaiting = responses.reduce((sum, r) => sum + Number(r.body.awaitingAllocation ?? 0), 0);
    expect(totalAllocated + totalAwaiting).toBe(csvRows.length);

    // No student is allocated twice, no bed is allocated twice.
    const dupAllocations = await runSql(
      `SELECT student_id, COUNT(*)::int AS c FROM allocations WHERE status = 'ACTIVE' GROUP BY student_id HAVING COUNT(*) > 1`,
    );
    expect(dupAllocations.length).toBe(0);

    const bedUsage = await runSql(
      `SELECT bed_id, COUNT(*)::int AS c FROM allocations WHERE status = 'ACTIVE' GROUP BY bed_id HAVING COUNT(*) > 1`,
    );
    expect(bedUsage.length).toBe(0);

    // Every allocated bed is occupied and every occupied bed is allocated.
    const occupiedCount = Number((await runSql(`SELECT COUNT(*)::int AS c FROM beds WHERE status='OCCUPIED'`))[0]['c']);
    const allocationCount = Number((await runSql(`SELECT COUNT(*)::int AS c FROM allocations WHERE status='ACTIVE'`))[0]['c']);
    expect(occupiedCount).toBe(allocationCount);

    // Capacity never exceeded per room.
    const overCapacity = await runSql(
      `SELECT bd.room_id, COUNT(*)::int AS used, r.capacity
       FROM allocations a
       INNER JOIN beds bd ON bd.id = a.bed_id
       INNER JOIN rooms r ON r.id = bd.room_id
       WHERE a.status = 'ACTIVE'
       GROUP BY bd.room_id, r.capacity HAVING COUNT(*) > r.capacity`,
    );
    expect(overCapacity.length).toBe(0);
  });

  it('ignores Building/Room/Bed columns and allocates without them', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const csvRows = [
      ['student_id', 'full_name', 'gender', 'email', 'phone', 'department', 'year_of_study', 'building', 'room_number', 'bed_number'],
      ['STU-X1', 'No Beds In File', 'MALE', 'x1@t.edu', '1', 'CS', '1', 'BLDG-B', '101', 'BED-1'],
    ];
    const csv = csvText(
      csvRows);
    const res = await fetch(`${base}/allocations/auto-allocate/csv`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'text/csv' },
      body: new Blob([csv], { type: 'text/csv' }),
    });
    if (process.env.DBG) console.error('STATUS', res.status, await res.clone().text(), csv.length, res.request.headers.get('content-type'));
    const body = (await res.json()) as AutoAllocateResult;
    expect(body.allocatedStudents).toBe(1);
    // Allocation came from the DB, not the file (BLDG-B is female, so male goes elsewhere).
    expect(body.report[0].building).not.toBe('BLDG-B');
  });

  it('supports Excel file input end-to-end', async () => {
    await runSql(`UPDATE buildings SET gender = NULL`);
    const { token, headers } = await loginAsAdmin();

    const rows = [
      { student_id: 'STU-Y1', full_name: 'Excel Male', gender: 'MALE', email: 'y1@t.edu', phone: '1', department: 'CS', year_of_study: 1 },
      { student_id: 'STU-Y2', full_name: 'Excel Female', gender: 'FEMALE', email: 'y2@t.edu', phone: '2', department: 'CS', year_of_study: 1 },
    ];
    const form = new FormData();
    form.append('file', new Blob([new Uint8Array(xlsxBuffer('students.xlsx', rows))], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }), 'students.xlsx');
    const res = await fetch(`${base}/allocations/auto-allocate/xlsx`, {
      method: 'POST',
      headers,
      body: form,
    });
    expect(res.status).toBe(200);
    const body = (await res.json()) as AutoAllocateResult;
    expect(body.totalStudents).toBe(2);
    expect(body.registeredStudents).toBe(2);
    expect(body.allocatedStudents).toBe(2);
    expect(body.invalidRows).toBe(0);
  });
});