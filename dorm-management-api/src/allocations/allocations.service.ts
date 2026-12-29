import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runInTx, runSql } from '../prisma/db-queries.js';
import { AllocateRoomDto } from './dto/allocate-room.dto.js';
import { TransferRoomDto } from './dto/transfer-room.dto.js';
import { BulkImportDto } from './dto/bulk-import-preview.dto.js';

@Injectable()
export class AllocationsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async allocate(dto: AllocateRoomDto) {
    void this.db;
    if (!dto.studentId || !dto.bedId) {
      throw new BadRequestException('studentId and bedId are required');
    }

    return runInTx(async (txRun) => {
      const beds = await txRun(
        `SELECT id, status FROM beds WHERE id = $1 FOR UPDATE`,
        [dto.bedId],
      );
      if (!beds[0]) {
        throw new NotFoundException('Bed not found');
      }
      if (String(beds[0]['status']) !== 'AVAILABLE') {
        throw new ConflictException(`Bed is currently ${String(beds[0]['status'])}`);
      }

      const activeAlloc = await txRun(
        `SELECT id FROM allocations
         WHERE student_id = $1 AND academic_year_id = $2 AND status = 'ACTIVE'
         LIMIT 1`,
        [dto.studentId, dto.academicYearId],
      );
      if (activeAlloc.length > 0) {
        throw new ConflictException('Student already has an active allocation for this academic year');
      }

      const inserted = await txRun(
        `INSERT INTO allocations (student_id, bed_id, academic_year_id, status, notes)
         VALUES ($1, $2, $3, 'ACTIVE', $4)
         RETURNING id, student_id, bed_id, academic_year_id, status, notes, allocated_at`,
        [dto.studentId, dto.bedId, dto.academicYearId, dto.notes ?? null],
      );

      await txRun(
        `UPDATE beds SET status = 'OCCUPIED' WHERE id = $1`,
        [dto.bedId],
      );

      return inserted[0];
    });
  }

  async transfer(dto: TransferRoomDto) {
    if (!dto.studentId || !dto.newBedId) {
      throw new BadRequestException('studentId and newBedId are required');
    }

    return runInTx(async (txRun) => {
      const newBeds = await txRun(
        `SELECT id, status FROM beds WHERE id = $1 FOR UPDATE`,
        [dto.newBedId],
      );
      if (!newBeds[0]) {
        throw new NotFoundException('Target bed not found');
      }
      if (String(newBeds[0]['status']) !== 'AVAILABLE') {
        throw new ConflictException('Target bed is not available');
      }

      const current = await txRun(
        `SELECT id, bed_id, academic_year_id FROM allocations
         WHERE student_id = $1 AND status = 'ACTIVE'
         ORDER BY allocated_at DESC LIMIT 1 FOR UPDATE`,
        [dto.studentId],
      );
      if (!current[0]) {
        throw new NotFoundException('No active allocation found for student');
      }

      const oldBedId = String(current[0]['bed_id']);
      const academicYearId = String(current[0]['academic_year_id']);

      await txRun(
        `UPDATE allocations SET status = 'TRANSFERRED', released_at = NOW() WHERE id = $1`,
        [String(current[0]['id'])],
      );
      await txRun(`UPDATE beds SET status = 'AVAILABLE' WHERE id = $1`, [oldBedId]);

      const nextAlloc = await txRun(
        `INSERT INTO allocations (student_id, bed_id, academic_year_id, status, notes)
         VALUES ($1, $2, $3, 'ACTIVE', $4)
         RETURNING id, student_id, bed_id, academic_year_id, status, notes, allocated_at`,
        [dto.studentId, dto.newBedId, academicYearId, dto.notes ?? null],
      );

      await txRun(`UPDATE beds SET status = 'OCCUPIED' WHERE id = $1`, [dto.newBedId]);

      return nextAlloc[0];
    });
  }

  async history(studentId: string) {
    const allocations = await runSql(
      `SELECT id, bed_id, academic_year_id, status, notes, allocated_at, released_at
       FROM allocations WHERE student_id = $1 ORDER BY allocated_at DESC`,
      [studentId],
    );
    return { studentId, allocations };
  }

  async summary(academicYearId?: string) {
    const totalRows = await runSql(`SELECT COUNT(*)::int AS c FROM students`);
    const allocRows = academicYearId
      ? await runSql(
          `SELECT COUNT(DISTINCT student_id)::int AS c
           FROM allocations WHERE status = 'ACTIVE' AND academic_year_id = $1`,
          [academicYearId],
        )
      : await runSql(
          `SELECT COUNT(DISTINCT student_id)::int AS c
           FROM allocations WHERE status = 'ACTIVE'`,
        );

    const totalStudents = Number(totalRows[0]?.['c'] ?? 0);
    const allocated = Number(allocRows[0]?.['c'] ?? 0);
    const pending = Math.max(0, totalStudents - allocated);
    const allocationRate = totalStudents === 0 ? 0 : Number(((allocated / totalStudents) * 100).toFixed(1));

    return {
      academicYearId: academicYearId ?? null,
      totalStudents,
      allocated,
      pending,
      allocationRate,
    };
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
}
