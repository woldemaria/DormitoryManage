import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
  ForbiddenException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runInTx, runSql } from '../prisma/db-queries.js';
import { resolveStudentId as resolveStudentEntity } from '../common/student.util.js';
import { UserRole } from '../auth/roles.decorator.js';
import { AllocateRoomDto } from './dto/allocate-room.dto.js';
import { TransferRoomDto } from './dto/transfer-room.dto.js';
import { BulkImportDto } from './dto/bulk-import-preview.dto.js';

@Injectable()
export class AllocationsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async allocate(
    dto: AllocateRoomDto,
    actor: { userId: string; role: UserRole },
  ) {
    void this.db;

    const studentId = await this.resolveStudentId(dto.studentId);
    const academicYearId = await this.resolveAcademicYearId(
      dto.academicYearId ?? dto.academicYear,
    );
    const bedId = await this.resolveBedId(
      dto.bedId,
      dto.room ?? dto.roomNumber,
      dto.building,
      dto.roomType,
    );

    return runInTx(async (txRun) => {
      const beds = await txRun(
        `SELECT bd.id, bd.status, f.building_id
         FROM beds bd
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE bd.id = $1
         FOR UPDATE OF bd`,
        [bedId],
      );

      if (!beds[0]) throw new NotFoundException('Bed not found');

      if (actor.role === 'SUPERVISOR') {
        await this.assertSupervisorBuildingAccess(
          txRun,
          actor.userId,
          String(beds[0]['building_id']),
        );
      }

      if (String(beds[0]['status']) !== 'AVAILABLE') {
        throw new ConflictException(
          `Bed is currently ${String(beds[0]['status'])}`,
        );
      }

      const activeAlloc = await txRun(
        `SELECT id FROM allocations
         WHERE student_id = $1 AND academic_year_id = $2
           AND status = 'ACTIVE'
         LIMIT 1`,
        [studentId, academicYearId],
      );

      if (activeAlloc.length > 0) {
        throw new ConflictException(
          'Student already has an active allocation for this academic year',
        );
      }

      const inserted = await txRun(
        `INSERT INTO allocations
           (student_id, bed_id, academic_year_id, status, notes)
         VALUES ($1, $2, $3, 'ACTIVE', $4)
         RETURNING id, student_id, bed_id, academic_year_id,
                   status, notes, allocated_at`,
        [studentId, bedId, academicYearId, dto.notes ?? null],
      );

      await txRun(
        `UPDATE beds SET status = 'OCCUPIED' WHERE id = $1`,
        [bedId],
      );

      return inserted[0];
    });
  }

  private async resolveStudentId(rawStudentId?: string): Promise<string> {
    return resolveStudentEntity(rawStudentId);
  }

  private async resolveAcademicYearId(rawAcademicYear?: string): Promise<string> {
    const value = String(rawAcademicYear ?? '').trim();
    const uuidPattern =
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    if (value) {
      if (uuidPattern.test(value)) {
        const byId = await runSql(
          `SELECT id FROM academic_years WHERE id = $1 LIMIT 1`,
          [value],
        );
        if (byId[0]) return String(byId[0]['id']);
      }

      const byName = await runSql(
        `SELECT id FROM academic_years WHERE name = $1 ORDER BY is_current DESC LIMIT 1`,
        [value],
      );
      if (byName[0]) return String(byName[0]['id']);
    }

    const current = await runSql(
      `SELECT id FROM academic_years WHERE is_current = TRUE
       ORDER BY start_date DESC LIMIT 1`,
    );
    if (current[0]) return String(current[0]['id']);

    const any = await runSql(
      `SELECT id FROM academic_years ORDER BY start_date DESC LIMIT 1`,
    );
    if (any[0]) return String(any[0]['id']);

    throw new BadRequestException('No academic year found');
  }

  private async resolveBedId(
    rawBedId?: string,
    rawRoom?: string,
    building?: string,
    roomType?: string,
  ): Promise<string> {
    const bed = String(rawBedId ?? '').trim();
    if (bed) {
      const rows = await runSql(
        `SELECT id FROM beds WHERE id = $1 OR bed_number = $1 LIMIT 1`,
        [bed],
      );
      if (!rows[0]) throw new NotFoundException('Bed not found');
      return String(rows[0]['id']);
    }

    const roomValue = String(rawRoom ?? '').trim();
    if (!roomValue) {
      throw new BadRequestException('bedId, room, or roomNumber is required');
    }

    const roomNumber = roomValue
      .replace(/^room\s*/i, '')
      .replace(/\s*\([^)]*\)\s*$/, '')
      .trim();

    let rooms = await runSql(
      `SELECT r.id
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       WHERE r.room_number = $1
         AND ($2::text IS NULL OR b.code = $2 OR b.name ILIKE $2)
         AND ($3::text IS NULL OR r.room_type = $3)
       LIMIT 1`,
      [roomNumber, building ?? null, roomType ? roomType.toUpperCase() : null],
    );

    if (!rooms[0] && roomType) {
      rooms = await runSql(
        `SELECT r.id
         FROM rooms r
         INNER JOIN floors f ON f.id = r.floor_id
         INNER JOIN buildings b ON b.id = f.building_id
         WHERE r.room_number = $1
           AND ($2::text IS NULL OR b.code = $2 OR b.name ILIKE $2)
         LIMIT 1`,
        [roomNumber, building ?? null],
      );
    }

    if (!rooms[0]) {
      throw new BadRequestException(`Room '${rawRoom}' was not found`);
    }

    const beds = await runSql(
      `SELECT id FROM beds
       WHERE room_id = $1 AND status = 'AVAILABLE'
       ORDER BY bed_number
       LIMIT 1`,
      [String(rooms[0]['id'])],
    );
    if (!beds[0]) {
      throw new ConflictException(`No available bed in room '${roomNumber}'`);
    }
    return String(beds[0]['id']);
  }

  async transfer(
    dto: TransferRoomDto,
    actor: { userId: string; role: UserRole },
  ) {
    if (!dto.studentId || !dto.newBedId) {
      throw new BadRequestException('studentId and newBedId are required');
    }

    return runInTx(async (txRun) => {
      const newBeds = await txRun(
        `SELECT bd.id, bd.status, f.building_id
         FROM beds bd
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE bd.id = $1
         FOR UPDATE OF bd`,
        [dto.newBedId],
      );

      if (!newBeds[0]) throw new NotFoundException('Target bed not found');

      if (String(newBeds[0]['status']) !== 'AVAILABLE') {
        throw new ConflictException('Target bed is not available');
      }

      const current = await txRun(
        `SELECT a.id, a.bed_id, a.academic_year_id, f.building_id
         FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE a.student_id = $1 AND a.status = 'ACTIVE'
         ORDER BY a.allocated_at DESC
         LIMIT 1
         FOR UPDATE OF a`,
        [dto.studentId],
      );

      if (!current[0]) {
        throw new NotFoundException('No active allocation found for student');
      }

      if (actor.role === 'SUPERVISOR') {
        await this.assertSupervisorBuildingAccess(
          txRun,
          actor.userId,
          String(current[0]['building_id']),
        );
        await this.assertSupervisorBuildingAccess(
          txRun,
          actor.userId,
          String(newBeds[0]['building_id']),
        );
      }

      const oldBedId = String(current[0]['bed_id']);
      const academicYearId = String(current[0]['academic_year_id']);

      await txRun(
        `UPDATE allocations
         SET status = 'TRANSFERRED', released_at = NOW()
         WHERE id = $1`,
        [String(current[0]['id'])],
      );

      await txRun(
        `UPDATE beds SET status = 'AVAILABLE' WHERE id = $1`,
        [oldBedId],
      );

      const nextAlloc = await txRun(
        `INSERT INTO allocations
           (student_id, bed_id, academic_year_id, status, notes)
         VALUES ($1, $2, $3, 'ACTIVE', $4)
         RETURNING id, student_id, bed_id, academic_year_id,
                   status, notes, allocated_at`,
        [dto.studentId, dto.newBedId, academicYearId, dto.notes ?? null],
      );

      await txRun(
        `UPDATE beds SET status = 'OCCUPIED' WHERE id = $1`,
        [dto.newBedId],
      );

      return nextAlloc[0];
    });
  }

  async history(
    studentId: string,
    user?: { userId: string; role: UserRole },
  ) {
    if (user?.role === 'STUDENT') {
      const own = await runSql(
        `SELECT id FROM students
         WHERE id = $1 AND user_id = $2 LIMIT 1`,
        [studentId, user.userId],
      );
      if (!own.length) {
        throw new ForbiddenException('Access denied');
      }
    }

    let allocations;
    if (user?.role === 'SUPERVISOR') {
      allocations = await runSql(
        `SELECT a.id, a.bed_id, a.academic_year_id, a.status,
                a.notes, a.allocated_at, a.released_at
         FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE a.student_id = $1
           AND EXISTS (
             SELECT 1 FROM supervisor_building_assignments sba
             WHERE sba.supervisor_id = $2
               AND sba.building_id = f.building_id
               AND sba.is_active = TRUE
           )
         ORDER BY a.allocated_at DESC`,
        [studentId, user.userId],
      );
    } else {
      allocations = await runSql(
        `SELECT id, bed_id, academic_year_id, status,
                notes, allocated_at, released_at
         FROM allocations
         WHERE student_id = $1
         ORDER BY allocated_at DESC`,
        [studentId],
      );
    }

    return { studentId, allocations };
  }

  async summary(
    academicYearId?: string,
    actor?: { userId: string; role: UserRole },
  ) {
    if (actor?.role === 'SUPERVISOR') {
      const params: unknown[] = [actor.userId];
      let yearFilter = '';

      if (academicYearId) {
        params.push(academicYearId);
        yearFilter = `AND a.academic_year_id = $2`;
      }

      const allocatedRows = await runSql(
        `SELECT COUNT(DISTINCT a.student_id)::int AS c
         FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE a.status = 'ACTIVE'
           ${yearFilter}
           AND EXISTS (
             SELECT 1 FROM supervisor_building_assignments sba
             WHERE sba.supervisor_id = $1
               AND sba.building_id = f.building_id
               AND sba.is_active = TRUE
           )`,
        params,
      );

      const allocated = Number(allocatedRows[0]?.['c'] ?? 0);

      // The schema has no independent student-to-building assignment.
      // A building-scoped pending-student denominator cannot be calculated.
      return {
        academicYearId: academicYearId ?? null,
        totalStudents: null,
        allocated,
        pending: null,
        allocationRate: null,
      };
    }

    const totalRows = await runSql(
      `SELECT COUNT(*)::int AS c FROM students`,
    );

    const allocRows = academicYearId
      ? await runSql(
          `SELECT COUNT(DISTINCT student_id)::int AS c
           FROM allocations
           WHERE status = 'ACTIVE' AND academic_year_id = $1`,
          [academicYearId],
        )
      : await runSql(
          `SELECT COUNT(DISTINCT student_id)::int AS c
           FROM allocations WHERE status = 'ACTIVE'`,
        );

    const totalStudents = Number(totalRows[0]?.['c'] ?? 0);
    const allocated = Number(allocRows[0]?.['c'] ?? 0);
    const pending = Math.max(0, totalStudents - allocated);
    const allocationRate = totalStudents === 0
      ? 0
      : Number(((allocated / totalStudents) * 100).toFixed(1));

    return {
      academicYearId: academicYearId ?? null,
      totalStudents,
      allocated,
      pending,
      allocationRate,
    };
  }

  private async assertSupervisorBuildingAccess(
    txRun: (
      query: string,
      params?: unknown[],
    ) => Promise<Record<string, unknown>[]>,
    supervisorId: string,
    buildingId: string,
  ): Promise<void> {
    const rows = await txRun(
      `SELECT id
       FROM supervisor_building_assignments
       WHERE supervisor_id = $1
         AND building_id = $2
         AND is_active = TRUE
       LIMIT 1`,
      [supervisorId, buildingId],
    );

    if (!rows.length) {
      throw new ForbiddenException(
        'You are not assigned to this building',
      );
    }
  }

  async importBatch(dto: BulkImportDto, uploadedById: string) {
    const batchId = crypto.randomUUID();
    const results = dto.rows.map((row, idx) => {
      const valid = Boolean(row.studentId?.trim() && row.fullName?.trim() && row.department?.trim());
      return {
        rowNumber: idx + 1,
        studentId: row.studentId,
        isSuccess: valid,
        errorMessage: valid ? null : 'Missing required studentId, fullName, or department',
      };
    });

    const successCount = results.filter((r) => r.isSuccess).length;
    const failedCount = results.length - successCount;

    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'BULK_IMPORT', 'allocations', $2, $3::jsonb)`,
      [
        uploadedById,
        batchId,
        JSON.stringify({ fileName: dto.fileName, totalRows: results.length, successCount, failedCount }),
      ],
    );

    return {
      batchId,
      fileName: dto.fileName,
      uploadedById,
      totalRows: results.length,
      successCount,
      failedCount,
      status: failedCount === 0 ? 'COMPLETED' : successCount === 0 ? 'FAILED' : 'PARTIAL',
      rows: results,
    };
  }

  async getMyAllocation(userId: string) {
    if (!userId) {
      return null;
    }
    const rows = await runSql(
      `SELECT
         a.id,
         a.student_id,
         a.bed_id,
         a.status,
         a.allocated_at,
         a.released_at,
         s.student_id AS student_code,
         s.full_name,
         b.bed_number AS bed_code,
         r.room_number,
         NULL::int AS floor_number,
         bg.code AS building_code,
         bg.name AS building_name
       FROM allocations a
       INNER JOIN students s ON s.id = a.student_id
       LEFT JOIN beds b ON b.id = a.bed_id
       LEFT JOIN rooms r ON r.id = b.room_id
       LEFT JOIN floors f ON f.id = r.floor_id
       LEFT JOIN buildings bg ON bg.id = f.building_id
       WHERE s.user_id = $1
       ORDER BY
         CASE WHEN a.status = 'ACTIVE' THEN 0 ELSE 1 END,
         a.allocated_at DESC NULLS LAST
       LIMIT 1`,
      [userId],
    );
    return rows[0] ?? null;
  }
}
