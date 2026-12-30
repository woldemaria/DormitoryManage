import { Injectable, BadRequestException, NotFoundException } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { runInTx, runSql } from '../prisma/db-queries.js';
import { parseXlsxFile, parseCsvFile } from '../import-export/import-export.service.js';

export type RowRegistrationStatus = 'REGISTERED' | 'DUPLICATE' | 'INVALID';
export type RowAllocationStatus =
  | 'ALLOCATED'
  | 'NO_BED_AVAILABLE'
  | 'FAILED'
  | 'DUPLICATE_EXISTING';

export interface AllocationRowResult {
  rowNumber: number;
  studentId: string;
  fullName: string;
  gender: string;
  department: string | null;
  registrationStatus: RowRegistrationStatus;
  allocationStatus: RowAllocationStatus;
  building: string | null;
  room: string | null;
  bed: string | null;
  error: string | null;
}

export interface AutoAllocateResult {
  totalStudents: number;
  registeredStudents: number;
  allocatedStudents: number;
  awaitingAllocation: number;
  invalidRows: number;
  allocationFailures: number;
  batchId: string;
  report: AllocationRowResult[];
}

interface StudentForm {
  studentId: string;
  fullName: string;
  gender: 'MALE' | 'FEMALE';
  email: string | null;
  phone: string | null;
  department: string | null;
  yearOfStudy: number;
}

const REQUIRED_COLUMNS = ['student_id', 'full_name', 'gender'];
const OPTIONAL_COLUMN_ALIASES: Record<string, string[]> = {
  student_id: ['student id', 'studentid', 'student_number', 'student no', 'matric_number', 'matric no'],
  full_name: ['full name', 'name', 'fullname', 'student_name', 'student name'],
  gender: ['sex'],
  email: ['email address'],
  phone: ['telephone', 'mobile', 'phone_number', 'phone number'],
  department: ['dept', 'department name', 'course', 'faculty'],
  year_of_study: ['year', 'academic year', 'year_of_study', 'year of study', 'level'],
  academic_year: ['academic year', 'ay'],
  dormitory: ['dormitory', 'dorm', 'residential hall', 'housing'],
};

@Injectable()
export class AutoAllocateService {
  async autoAllocate(
    buffer: Buffer,
    format: 'xlsx' | 'csv',
    uploadedById: string,
  ): Promise<AutoAllocateResult> {
    const rows = format === 'xlsx'
      ? await parseXlsxFile(buffer)
      : parseCsvFile(buffer);

    const batchId = randomUUID();
    const report: AllocationRowResult[] = [];
    let registeredStudents = 0;
    let allocatedStudents = 0;
    let invalidRows = 0;
    let allocationFailures = 0;
    let awaitingAllocation = 0;

    if (rows.length === 0) {
      throw new BadRequestException('File contains no data rows');
    }

    const columns = this.normalizeHeaders(rows[0] ? Object.keys(rows[0]) : []);
    const missing = REQUIRED_COLUMNS.filter((c) => !columns.has(c));
    if (missing.length > 0) {
      throw new BadRequestException(`Missing required columns: ${missing.join(', ')}`);
    }

    const academicYearId = await this.resolveAcademicYearId();
    if (!academicYearId) {
      throw new BadRequestException('No current academic year configured');
    }

    // Fast pre-check for duplicate student ids inside the same file.
    const seenInFile = new Map<string, number>();

    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      const rowNumber = i + 2;

      try {
        const form = this.parseStudentRow(row, columns);

        if (!form.studentId) {
          throw new Error('student_id is required');
        }
        if (!form.fullName) {
          throw new Error('full_name is required');
        }
        if (!['MALE', 'FEMALE'].includes(form.gender)) {
          throw new Error("gender must be 'MALE' or 'FEMALE'");
        }
        if (form.email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(form.email)) {
          throw new Error('Invalid email format');
        }
        if (form.department) {
          const deptId = await this.resolveDepartmentId(form.department);
          form.department = String(deptId);
        }

        const priorRow = seenInFile.get(form.studentId);
        if (priorRow !== undefined) {
          throw new Error(
            `Duplicate student_id '${form.studentId}' in file (first seen at row ${priorRow})`,
          );
        }
        seenInFile.set(form.studentId, rowNumber);

        let studentDbId: string;
        let registrationStatus: RowRegistrationStatus;

        const existing = await runSql(
          `SELECT id FROM students WHERE student_id = $1 LIMIT 1`,
          [form.studentId],
        );

        if (existing.length > 0) {
          studentDbId = String(existing[0]['id']);
          registrationStatus = 'DUPLICATE';
        } else {
          const deptId = await this.resolveRequiredDepartmentId(form);
          const inserted = await runInTx(async (txRun) => {
            // Unique constraint on students.student_id is the real guard;
            // ON CONFLICT keeps concurrent imports from double-registering.
            return txRun(
              `INSERT INTO students (
                 student_id, full_name, email, phone, department_id, academic_year_id,
                 year_of_study, gender, status
               )
               VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'ACTIVE')
               ON CONFLICT (student_id) DO NOTHING
               RETURNING id`,
              [
                form.studentId,
                form.fullName,
                form.email,
                form.phone,
                deptId,
                academicYearId,
                form.yearOfStudy,
                form.gender,
              ],
            );
          });

          if (inserted.length === 0) {
            const existingAgain = await runSql(
              `SELECT id FROM students WHERE student_id = $1 LIMIT 1`,
              [form.studentId],
            );
            if (existingAgain.length === 0) {
              throw new Error('Concurrent insert conflict for student; please retry');
            }
            studentDbId = String(existingAgain[0]['id']);
            registrationStatus = 'DUPLICATE';
          } else {
            studentDbId = String(inserted[0]['id']);
            registrationStatus = 'REGISTERED';
            registeredStudents++;
          }
        }

        const allocationResult = await this.allocateStudentBed(
          studentDbId,
          form.gender,
          academicYearId,
        );

        report.push({
          rowNumber,
          studentId: form.studentId,
          fullName: form.fullName,
          gender: form.gender,
          department: this.departmentLabel(row, columns),
          registrationStatus,
          allocationStatus: allocationResult.status,
          building: allocationResult.building,
          room: allocationResult.room,
          bed: allocationResult.bed,
          error: allocationResult.error,
        });

        if (allocationResult.status === 'ALLOCATED') {
          allocatedStudents++;
        } else if (allocationResult.status === 'NO_BED_AVAILABLE') {
          awaitingAllocation++;
        } else {
          allocationFailures++;
        }
      } catch (e) {
        invalidRows++;
        report.push({
          rowNumber,
          studentId: this.value(row, this.columnsFor(row), 'student_id'),
          fullName: this.value(row, this.columnsFor(row), 'full_name'),
          gender: this.value(row, this.columnsFor(row), 'gender').toUpperCase(),
          department: this.value(row, this.columnsFor(row), 'department') || null,
          registrationStatus: 'INVALID',
          allocationStatus: 'FAILED',
          building: null,
          room: null,
          bed: null,
          error: e instanceof Error ? e.message : String(e),
        });
      }
    }

    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'AUTO_ALLOCATE', 'students', $2, $3::jsonb)`,
      [uploadedById, batchId, JSON.stringify({
        totalStudents: rows.length,
        registeredStudents,
        allocatedStudents,
        awaitingAllocation,
        invalidRows,
        allocationFailures,
        format,
        report,
      })],
    );

    return {
      totalStudents: rows.length,
      registeredStudents,
      allocatedStudents,
      awaitingAllocation,
      invalidRows,
      allocationFailures,
      batchId,
      report,
    };
  }

  private normalizeHeaders(keys: string[]): Set<string> {
    const set = new Set<string>();
    for (const key of keys) {
      if (key == null) continue;
      const normalized = this.normalizeHeader(key);
      set.add(normalized);
      for (const alias of OPTIONAL_COLUMN_ALIASES[normalized] ?? []) {
        set.add(alias);
      }
    }
    return set;
  }

  private normalizeHeader(value: string): string {
    return String(value)
      .trim()
      .toLowerCase()
      .replace(/[\s\-]+/g, '_')
      .replace(/[()]/g, '');
  }

  private columnsFor(row: Record<string, unknown>) {
    const map = new Map<string, string>();
    for (const key of Object.keys(row)) {
      map.set(this.normalizeHeader(key), key);
    }
    return map;
  }

  private cellText(row: Record<string, unknown>, column: string | undefined): string {
    if (!column) return '';
    const value = row[column];
    if (value == null) return '';
    if (value instanceof Date) return value.toISOString().slice(0, 10);
    if (typeof value === 'number') return String(value);
    return String(value).trim();
  }

  private parseStudentRow(
    row: Record<string, unknown>,
    columns: Set<string>,
  ): StudentForm {
    const cols = this.columnsFor(row);
    const studentId = this.value(row, cols, 'student_id');
    const fullName = this.value(row, cols, 'full_name');
    const genderRaw = this.value(row, cols, 'gender').toUpperCase();
    const email = this.value(row, cols, 'email') || null;
    const phone = this.value(row, cols, 'phone') || null;
    const department = this.value(row, cols, 'department') || null;

    let yearOfStudy = 1;
    const yearRaw = this.value(row, cols, 'year_of_study');
    if (yearRaw) {
      const parsed = Number(yearRaw);
      if (!Number.isFinite(parsed)) {
        throw new Error('year_of_study must be a number');
      }
      yearOfStudy = Math.trunc(parsed);
    }

    return {
      studentId,
      fullName,
      gender: genderRaw === '' ? 'MALE' : (genderRaw as 'MALE' | 'FEMALE'),
      email,
      phone,
      department,
      yearOfStudy,
    };
  }

  private value(
    row: Record<string, unknown>,
    cols: Map<string, string>,
    canonical: string,
  ): string {
    const header = cols.get(canonical) ?? cols.get(this.normalizeHeader(canonical));
    if (!header) return '';
    return this.cellText(row, header);
  }

  private departmentLabel(
    row: Record<string, unknown>,
    columns: Set<string>,
  ): string | null {
    const cols = this.columnsFor(row);
    const raw = this.value(row, cols, 'department');
    return raw || null;
  }

  private async resolveRequiredDepartmentId(form: StudentForm): Promise<string> {
    if (!form.department) {
      throw new Error('department is required');
    }
    return this.resolveDepartmentId(form.department);
  }

  private async resolveDepartmentId(department: string): Promise<string> {
    const rows = await runSql(
      `SELECT id FROM departments
       WHERE UPPER(code) = UPPER($1) OR LOWER(name) = LOWER($1)
       LIMIT 1`,
      [department],
    );
    if (!rows[0]) {
      throw new Error(`Department '${department}' not found`);
    }
    return String(rows[0]['id']);
  }

  private async resolveAcademicYearId(): Promise<string | null> {
    const rows = await runSql(
      `SELECT id FROM academic_years WHERE is_current = TRUE ORDER BY start_date DESC LIMIT 1`,
    );
    if (rows[0]) return String(rows[0]['id']);
    const fallback = await runSql(
      `SELECT id FROM academic_years ORDER BY start_date DESC LIMIT 1`,
    );
    return fallback[0] ? String(fallback[0]['id']) : null;
  }

  private async allocateStudentBed(
    studentDbId: string,
    gender: 'MALE' | 'FEMALE',
    academicYearId: string,
  ): Promise<{
    status: RowAllocationStatus;
    building: string | null;
    room: string | null;
    bed: string | null;
    error: string | null;
  }> {
    try {
      return await runInTx(async (txRun) => {
        const existing = await txRun(
          `SELECT a.id FROM allocations a
           WHERE a.student_id = $1 AND a.academic_year_id = $2 AND a.status = 'ACTIVE'
           LIMIT 1`,
          [studentDbId, academicYearId],
        );
        if (existing.length > 0) {
          return {
            status: 'DUPLICATE_EXISTING' as RowAllocationStatus,
            building: null,
            room: null,
            bed: null,
            error: `Student already has an active allocation for this academic year`,
          };
        }

        // Serialize concurrent allocation attempts that target the same
        // building/floor/room so capacity counting stays consistent.
        await txRun(`SELECT pg_advisory_xact_lock(hashtext($1))`, [
          `allocation:${gender}`,
        ]);

        // Lock candidate beds in deterministic order to avoid deadlocks.
        const candidates = await txRun(
          `SELECT bd.id, bd.room_id, bd.bed_number,
                  r.room_number, r.capacity,
                  b.code AS building_code, b.gender AS building_gender
           FROM beds bd
           INNER JOIN rooms r ON r.id = bd.room_id
           INNER JOIN floors f ON f.id = r.floor_id
           INNER JOIN buildings b ON b.id = f.building_id
           WHERE bd.status = 'AVAILABLE'
             AND (b.gender IS NULL OR UPPER(b.gender) = UPPER($1))
           ORDER BY b.code ASC, f.number ASC, r.room_number ASC, bd.bed_number ASC
           FOR UPDATE OF bd SKIP LOCKED`,
          [gender],
        );

        const occupiedBedIds = new Set<string>();
        if (candidates.length > 0) {
          const activeAllocations = await txRun(
            `SELECT bed_id FROM allocations WHERE status = 'ACTIVE'`,
          );
          for (const row of activeAllocations) {
            occupiedBedIds.add(String(row['bed_id']));
          }
        }

        const candidate = candidates.find((row) => {
          const bedId = String(row['id']);
          if (occupiedBedIds.has(bedId)) return false;
          const allocatedInRoom = this.countRoomAllocations(
            candidates,
            String(row['room_id']),
            occupiedBedIds,
          );
          return allocatedInRoom < Number(row['capacity']);
        });

        if (!candidate) {
          return {
            status: 'NO_BED_AVAILABLE' as RowAllocationStatus,
            building: null,
            room: null,
            bed: null,
            error: 'No available bed in any gender-eligible building',
          };
        }

        const bedId = String(candidate['id']);

        const claimed = await txRun(
          `INSERT INTO allocations (student_id, bed_id, academic_year_id, status, notes)
           VALUES ($1, $2, $3, 'ACTIVE', 'Auto-allocated')
           ON CONFLICT (bed_id) WHERE status = 'ACTIVE' DO NOTHING
           RETURNING id`,
          [studentDbId, bedId, academicYearId],
        );

        if (claimed.length === 0) {
          return {
            status: 'NO_BED_AVAILABLE' as RowAllocationStatus,
            building: null,
            room: null,
            bed: null,
            error: 'Bed was claimed by a concurrent allocation',
          };
        }

        await txRun(
          `UPDATE beds SET status = 'OCCUPIED' WHERE id = $1`,
          [bedId],
        );

        return {
          status: 'ALLOCATED' as RowAllocationStatus,
          building: String(candidate['building_code']),
          room: String(candidate['room_number']),
          bed: String(candidate['bed_number']),
          error: null,
        };
      });
    } catch (e) {
      return {
        status: 'FAILED' as RowAllocationStatus,
        building: null,
        room: null,
        bed: null,
        error: e instanceof Error ? e.message : String(e),
      };
    }
  }

  private countRoomAllocations(
    candidates: Array<Record<string, unknown>>,
    roomId: string,
    occupiedBedIds: Set<string>,
  ): number {
    let count = 0;
    const seen = new Set<string>();
    for (const row of candidates) {
      if (String(row['room_id']) !== roomId) continue;
      const bedId = String(row['id']);
      if (occupiedBedIds.has(bedId)) continue;
      if (seen.has(bedId)) continue;
      seen.add(bedId);
      count++;
    }
    return count;
  }

  async buildReportXlsx(result: AutoAllocateResult): Promise<Buffer> {
    const ExcelJS = await import('exceljs');
    const workbook = new ExcelJS.Workbook();
    const sheet = workbook.addWorksheet('Allocation Report');

    sheet.addRow([
      'Row',
      'Student ID',
      'Full Name',
      'Gender',
      'Department',
      'Registration',
      'Allocation',
      'Building',
      'Room',
      'Bed',
      'Error',
    ]);

    for (const r of result.report) {
      sheet.addRow([
        r.rowNumber,
        r.studentId,
        r.fullName,
        r.gender,
        r.department ?? '',
        r.registrationStatus,
        r.allocationStatus,
        r.building ?? '',
        r.room ?? '',
        r.bed ?? '',
        r.error ?? '',
      ]);
    }

    sheet.addRow([]);
    sheet.addRow(['SUMMARY']);
    sheet.addRow(['Total Students', result.totalStudents]);
    sheet.addRow(['Registered Students', result.registeredStudents]);
    sheet.addRow(['Allocated Students', result.allocatedStudents]);
    sheet.addRow(['Awaiting Allocation', result.awaitingAllocation]);
    sheet.addRow(['Invalid Rows', result.invalidRows]);
    sheet.addRow(['Allocation Failures', result.allocationFailures]);

    const buf = await workbook.xlsx.writeBuffer();
    return Buffer.from(buf as ArrayBuffer);
  }

  async getReport(batchId: string): Promise<AutoAllocateResult> {
    const rows = await runSql(
      `SELECT metadata FROM audit_logs
       WHERE entity = 'students' AND action = 'AUTO_ALLOCATE' AND entity_id = $1
       LIMIT 1`,
      [batchId],
    );
    if (!rows[0]) {
      throw new NotFoundException('Batch not found');
    }
    const meta = JSON.parse(String(rows[0]['metadata']));
    return {
      totalStudents: meta.totalStudents ?? 0,
      registeredStudents: meta.registeredStudents ?? 0,
      allocatedStudents: meta.allocatedStudents ?? 0,
      awaitingAllocation: meta.awaitingAllocation ?? 0,
      invalidRows: meta.invalidRows ?? 0,
      allocationFailures: meta.allocationFailures ?? 0,
      batchId,
      report: meta.report ?? [],
    };
  }
}