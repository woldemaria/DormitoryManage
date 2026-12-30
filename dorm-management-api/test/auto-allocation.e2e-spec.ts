import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { Buffer } from 'buffer';
import {
  closeDbClient,
  connectDbClient,
  runSql,
} from '../src/prisma/db-queries.js';
import { restoreAccommodationFixtures } from './helpers/seed-fixtures.js';

interface PreviewResult {
  batchId: string;
  totalRows: number;
  registeredStudents: number;
  eligibleStudents: number;
  invalidRows: number;
  duplicateRows: number;
  alreadyAllocated: number;
  previewAllocated: number;
  noBedAvailable: number;
  report: RowResult[];
  rows: RowResult[];
  summary: Record<string, number>;
}

interface ConfirmResult {
  batchId: string;
  totalRows: number;
  registeredStudents: number;
  allocatedStudents: number;
  awaitingAllocation: number;
  invalidRows: number;
  allocationFailures: number;
  report: RowResult[];
}

interface RowResult {
  rowNumber: number;
  studentId: string;
  fullName: string;
  gender: string;
  registrationStatus: string;
  allocationStatus: string;
  building: string | null;
  room: string | null;
  bed: string | null;
  priorityScore: number | null;
  reason: string | null;
  error: string | null;
}

let server: { close: () => Promise<void>; getHttpServer: () => { address: () => { port: number } } };
let base: string;

function csvText(rows: Array<Record<string, unknown>>): string {
  const header = Object.keys(rows[0]);
  const escape = (v: unknown) => {
    const s = v == null ? '' : String(v);
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const lines = [header.join(',')];
  for (const row of rows) lines.push(header.map((h) => escape(row[h])).join(','));
  return lines.join('\n');
}

function xlsxBuffer(rows: Array<Record<string, unknown>>): Promise<Buffer> {
  return import('exceljs').then(async (ExcelJS) => {
    const wb = new ExcelJS.Workbook();
    const ws = wb.addWorksheet('Students');
    ws.addRow(Object.keys(rows[0]));
    for (const row of rows) ws.addRow(Object.values(row));
    const buf = await wb.xlsx.writeBuffer();
    return Buffer.from(buf as ArrayBuffer);
  });
}

function multipart(
  buffer: Buffer,
  filename: string,
  contentType = 'application/octet-stream',
): FormData {
  const form = new FormData();
  form.append(
    'file',
    new Blob([new Uint8Array(buffer)], { type: contentType }),
    filename,
  );
  return form;
}

function loginAsAdmin(): Promise<{ headers: Record<string, string> }> {
  return fetch(`${base}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: process.env['SEED_ADMIN_EMAIL'] ?? 'admin@dorm.edu',
      password: process.env['SEED_ADMIN_PASSWORD'] ?? 'Admin@12345',
    }),
  }).then(async (res) => {
    const body = (await res.json()) as Record<string, unknown>;
    expect(res.status).toBe(201);
    const token = body['accessToken'] ?? body['access_token'] ?? body['token'];
    expect(token).toBeTruthy();
    return { headers: { Authorization: `Bearer ${String(token)}` } };
  });
}

async function previewCsv(
  headers: Record<string, string>,
  csv: string,
): Promise<PreviewResult> {
  const res = await fetch(`${base}/allocations/import/preview/csv`, {
    method: 'POST',
    headers,
    body: multipart(Buffer.from(csv), 'students.csv', 'text/csv'),
  });
  const text = await res.text();
  expect(res.status, text).toBe(201);
  return JSON.parse(text) as PreviewResult;
}

async function previewXlsx(
  headers: Record<string, string>,
  rows: Array<Record<string, unknown>>,
): Promise<PreviewResult> {
  const buf = await xlsxBuffer(rows);
  const res = await fetch(`${base}/allocations/import/preview/xlsx`, {
    method: 'POST',
    headers,
    body: multipart(
      buf,
      'students.xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    ),
  });
  const text = await res.text();
  expect(res.status, text).toBe(201);
  return JSON.parse(text) as PreviewResult;
}

async function confirm(
  headers: Record<string, string>,
  batchId: string,
): Promise<ConfirmResult> {
  const res = await fetch(`${base}/allocations/import/confirm`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({ batchId }),
  });
  const text = await res.text();
  expect(res.status, text).toBe(201);
  return JSON.parse(text) as ConfirmResult;
}

/** Insert a registered student directly (registration is a separate operation). */
async function registerStudent(input: {
  studentId: string;
  fullName: string;
  gender: 'MALE' | 'FEMALE';
  yearOfStudy?: number;
  eligible?: boolean;
  accessibilityRequired?: boolean;
  specialAccommodation?: string | null;
  isReturning?: boolean;
  departmentId?: string;
}): Promise<void> {
  const dept = await runSql(`SELECT id FROM departments ORDER BY code LIMIT 1`);
  const year = await runSql(
    `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
  );
  const departmentId = input.departmentId ?? String(dept[0]['id']);
  const academicYearId = String(year[0]['id']);
  await runSql(
    `INSERT INTO students
       (student_id, full_name, department_id, academic_year_id, year_of_study, gender,
        eligible_for_allocation, accessibility_required, special_accommodation,
        is_returning_student)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
    [
      input.studentId,
      input.fullName,
      departmentId,
      academicYearId,
      input.yearOfStudy ?? 1,
      input.gender,
      input.eligible ?? true,
      input.accessibilityRequired ?? false,
      input.specialAccommodation ?? null,
      input.isReturning ?? false,
    ],
  );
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

async function bedCapacity(): Promise<number> {
  const rows = await runSql(`SELECT COUNT(*)::int AS c FROM beds`);
  return Number(rows[0]['c']);
}

describe('student allocation system', () => {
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

  it('allocates registered students from a CSV preview and confirms atomically', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-1001', fullName: 'Abebe Kebede', gender: 'MALE', yearOfStudy: 2 });
    await registerStudent({ studentId: 'STU-1002', fullName: 'Birtukan Seyoum', gender: 'FEMALE', yearOfStudy: 3 });
    await registerStudent({ studentId: 'STU-1003', fullName: 'Chala Bekele', gender: 'MALE', yearOfStudy: 1 });

    const csv = csvText([
      { 'Student ID': 'STU-1001', 'Full Name': 'Abebe Kebede', Gender: 'MALE', Department: 'CS', 'Academic Year': 2 },
      { 'Student ID': 'STU-1002', 'Full Name': 'Birtukan Seyoum', Gender: 'FEMALE', Department: 'CS', 'Academic Year': 3 },
      { 'Student ID': 'STU-1003', 'Full Name': 'Chala Bekele', Gender: 'MALE', Department: 'CS', 'Academic Year': 1 },
    ]);

    const preview = await previewCsv(headers, csv);
    expect(preview.totalRows).toBe(3);
    expect(preview.registeredStudents).toBe(3);
    expect(preview.invalidRows).toBe(0);
    expect(preview.previewAllocated).toBe(3);

    // Preview must not write any allocation or change bed status.
    const beforeConfirm = await runSql(`SELECT COUNT(*)::int AS c FROM allocations`);
    expect(Number(beforeConfirm[0]['c'])).toBe(0);

    const confirmed = await confirm(headers, preview.batchId);
    expect(confirmed.allocatedStudents).toBe(3);
    expect(confirmed.allocationFailures).toBe(0);

    const allocations = await runSql(
      `SELECT a.id, a.status, bd.status AS bed_status
       FROM allocations a INNER JOIN beds bd ON bd.id = a.bed_id
       WHERE a.status = 'ACTIVE'`,
    );
    expect(allocations.length).toBe(3);
    for (const row of allocations) expect(row['bed_status']).toBe('OCCUPIED');

    // No duplicate active allocation per student or per bed.
    const dupStudents = await runSql(
      `SELECT student_id, COUNT(*)::int AS c FROM allocations WHERE status='ACTIVE' GROUP BY student_id HAVING COUNT(*) > 1`,
    );
    expect(dupStudents.length).toBe(0);
    const dupBeds = await runSql(
      `SELECT bed_id, COUNT(*)::int AS c FROM allocations WHERE status='ACTIVE' GROUP BY bed_id HAVING COUNT(*) > 1`,
    );
    expect(dupBeds.length).toBe(0);
  });

  it('does not create students that are not registered', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-2001', fullName: 'Registered Student', gender: 'MALE' });

    const csv = csvText([
      { 'Student ID': 'STU-2001', 'Full Name': 'Registered Student', Gender: 'MALE' },
      { 'Student ID': 'STU-9999', 'Full Name': 'Ghost Student', Gender: 'FEMALE' },
    ]);
    const preview = await previewCsv(headers, csv);
    expect(preview.registeredStudents).toBe(1);
    expect(preview.invalidRows).toBe(1);
    const ghost = preview.report.find((r) => r.studentId === 'STU-9999');
    expect(ghost?.registrationStatus).toBe('INVALID');
    expect(ghost?.error).toMatch(/not registered/i);

    await confirm(headers, preview.batchId);
    const students = await runSql(`SELECT COUNT(*)::int AS c FROM students WHERE student_id = 'STU-9999'`);
    expect(Number(students[0]['c'])).toBe(0);
  });

  it('detects duplicate Student IDs within the file', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-3001', fullName: 'First', gender: 'MALE' });

    const csv = csvText([
      { 'Student ID': 'STU-3001', 'Full Name': 'First', Gender: 'MALE' },
      { 'Student ID': 'STU-3001', 'Full Name': 'First Again', Gender: 'MALE' },
    ]);
    const preview = await previewCsv(headers, csv);
    expect(preview.duplicateRows).toBe(1);
    const dup = preview.report.find((r) => r.allocationStatus === 'DUPLICATE_IN_FILE');
    expect(dup).toBeTruthy();
    expect(preview.previewAllocated).toBe(1);
  });

  it('rejects ineligible students and reports the reason', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-4001', fullName: 'Ineligible', gender: 'MALE', eligible: false });

    const csv = csvText([
      { 'Student ID': 'STU-4001', 'Full Name': 'Ineligible', Gender: 'MALE' },
    ]);
    const preview = await previewCsv(headers, csv);
    expect(preview.previewAllocated).toBe(0);
    const row = preview.report[0];
    expect(row.allocationStatus).toBe('INELIGIBLE');
    expect(row.error).toBeTruthy();
  });

  it('respects gender restrictions and room capacity', async () => {
    const { headers } = await loginAsAdmin();
    // Make every building male-only for this test.
    await runSql(`UPDATE buildings SET gender = 'MALE'`);
    await registerStudent({ studentId: 'STU-5001', fullName: 'Male Student', gender: 'MALE' });
    await registerStudent({ studentId: 'STU-5002', fullName: 'Female Student', gender: 'FEMALE' });

    const csv = csvText([
      { 'Student ID': 'STU-5001', 'Full Name': 'Male Student', Gender: 'MALE' },
      { 'Student ID': 'STU-5002', 'Full Name': 'Female Student', Gender: 'FEMALE' },
    ]);
    const preview = await previewCsv(headers, csv);
    const male = preview.report.find((r) => r.studentId === 'STU-5001');
    const female = preview.report.find((r) => r.studentId === 'STU-5002');
    expect(male?.allocationStatus).toBe('ALLOCATED');
    expect(female?.allocationStatus).toBe('NO_BED_AVAILABLE');
    expect(female?.error).toMatch(/Gender mismatch/i);

    await confirm(headers, preview.batchId);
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
  });

  it('never allocates occupied or maintenance beds', async () => {
    const { headers } = await loginAsAdmin();
    await runSql(`UPDATE beds SET status = 'MAINTENANCE'`);
    await registerStudent({ studentId: 'STU-6001', fullName: 'No Beds', gender: 'MALE' });

    const csv = csvText([{ 'Student ID': 'STU-6001', 'Full Name': 'No Beds', Gender: 'MALE' }]);
    const preview = await previewCsv(headers, csv);
    expect(preview.previewAllocated).toBe(0);
    expect(preview.report[0].allocationStatus).toBe('NO_BED_AVAILABLE');
  });

  it('rejects missing required columns with 400', async () => {
    const { headers } = await loginAsAdmin();
    const res = await fetch(`${base}/allocations/import/preview/csv`, {
      method: 'POST',
      headers,
      body: multipart(Buffer.from('foo,bar\n1,2\n'), 'bad.csv', 'text/csv'),
    });
    expect(res.status).toBe(400);
    const body = (await res.json()) as { message: string };
    expect(String(body.message)).toMatch(/Missing required column/i);
  });

  it('supports Excel file input end-to-end', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-7001', fullName: 'Excel Male', gender: 'MALE' });
    await registerStudent({ studentId: 'STU-7002', fullName: 'Excel Female', gender: 'FEMALE' });

    const preview = await previewXlsx(headers, [
      { 'Student ID': 'STU-7001', 'Full Name': 'Excel Male', Gender: 'MALE', 'Academic Year': 1 },
      { 'Student ID': 'STU-7002', 'Full Name': 'Excel Female', Gender: 'FEMALE', 'Academic Year': 1 },
    ]);
    expect(preview.registeredStudents).toBe(2);
    expect(preview.previewAllocated).toBe(2);
    const confirmed = await confirm(headers, preview.batchId);
    expect(confirmed.allocatedStudents).toBe(2);
  });

  it('handles insufficient beds and reports NO_BED_AVAILABLE rows', async () => {
    const { headers } = await loginAsAdmin();
    const capacity = await bedCapacity();
    const total = capacity + 3;
    const rows: Array<Record<string, unknown>> = [];
    for (let i = 0; i < total; i++) {
      const id = `STU-8${String(i).padStart(3, '0')}`;
      await registerStudent({ studentId: id, fullName: `Student ${i}`, gender: 'MALE' });
      rows.push({ 'Student ID': id, 'Full Name': `Student ${i}`, Gender: 'MALE' });
    }
    const preview = await previewCsv(headers, csvText(rows));
    expect(preview.previewAllocated).toBe(capacity);
    expect(preview.noBedAvailable).toBe(3);

    const confirmed = await confirm(headers, preview.batchId);
    expect(confirmed.allocatedStudents).toBe(capacity);
    expect(confirmed.awaitingAllocation).toBe(3);
  });

  it('preserves existing allocations and flags already allocated students', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-9001', fullName: 'Existing', gender: 'MALE' });
    await registerStudent({ studentId: 'STU-9002', fullName: 'New One', gender: 'MALE' });

    const first = await previewCsv(
      headers,
      csvText([{ 'Student ID': 'STU-9001', 'Full Name': 'Existing', Gender: 'MALE' }]),
    );
    await confirm(headers, first.batchId);

    const second = await previewCsv(
      headers,
      csvText([
        { 'Student ID': 'STU-9001', 'Full Name': 'Existing', Gender: 'MALE' },
        { 'Student ID': 'STU-9002', 'Full Name': 'New One', Gender: 'MALE' },
      ]),
    );
    const existing = second.report.find((r) => r.studentId === 'STU-9001');
    const fresh = second.report.find((r) => r.studentId === 'STU-9002');
    expect(existing?.allocationStatus).toBe('DUPLICATE_EXISTING');
    expect(fresh?.allocationStatus).toBe('ALLOCATED');

    await confirm(headers, second.batchId);
    const active = await runSql(
      `SELECT COUNT(*)::int AS c FROM allocations WHERE status = 'ACTIVE'`,
    );
    expect(Number(active[0]['c'])).toBe(2);
  });

  it('handles concurrent confirmations without double allocation', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-C001', fullName: 'Concurrent One', gender: 'MALE' });
    await registerStudent({ studentId: 'STU-C002', fullName: 'Concurrent Two', gender: 'MALE' });
    const csv = csvText([
      { 'Student ID': 'STU-C001', 'Full Name': 'Concurrent One', Gender: 'MALE' },
      { 'Student ID': 'STU-C002', 'Full Name': 'Concurrent Two', Gender: 'MALE' },
    ]);

    const p1 = await previewCsv(headers, csv);
    const p2 = await previewCsv(headers, csv);

    const responses = await Promise.all([
      fetch(`${base}/allocations/import/confirm`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ batchId: p1.batchId }),
      }).then((r) => r.json()),
      fetch(`${base}/allocations/import/confirm`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ batchId: p2.batchId }),
      }).then((r) => r.json()),
    ]);
    void responses;

    const dupStudents = await runSql(
      `SELECT student_id, COUNT(*)::int AS c FROM allocations WHERE status='ACTIVE' GROUP BY student_id HAVING COUNT(*) > 1`,
    );
    expect(dupStudents.length).toBe(0);
    const dupBeds = await runSql(
      `SELECT bed_id, COUNT(*)::int AS c FROM allocations WHERE status='ACTIVE' GROUP BY bed_id HAVING COUNT(*) > 1`,
    );
    expect(dupBeds.length).toBe(0);
    const occupied = Number((await runSql(`SELECT COUNT(*)::int AS c FROM beds WHERE status='OCCUPIED'`))[0]['c']);
    const active = Number((await runSql(`SELECT COUNT(*)::int AS c FROM allocations WHERE status='ACTIVE'`))[0]['c']);
    expect(occupied).toBe(active);
  });

  it('reports real dashboard statistics', async () => {
    const { headers } = await loginAsAdmin();
    await registerStudent({ studentId: 'STU-D001', fullName: 'Dash One', gender: 'MALE' });
    await registerStudent({ studentId: 'STU-D002', fullName: 'Dash Two', gender: 'FEMALE' });
    const csv = csvText([{ 'Student ID': 'STU-D001', 'Full Name': 'Dash One', Gender: 'MALE' }]);
    const preview = await previewCsv(headers, csv);
    await confirm(headers, preview.batchId);

    const res = await fetch(`${base}/allocations/stats/dashboard`, { headers });
    expect(res.status).toBe(200);
    const body = (await res.json()) as Record<string, unknown>;
    expect(body['totalStudents']).toBe(2);
    expect(body['allocatedStudents']).toBe(1);
    expect(body['availableBeds']).toBe((await bedCapacity()) - 1);
    expect(Array.isArray(body['buildings'])).toBe(true);
  });
});