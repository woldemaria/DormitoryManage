import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Param,
  Post,
  Query,
  Req,
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles, UserRole } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { AllocationsService } from './allocations.service.js';
import { AutoAllocateService, AutoAllocateResult } from './auto-allocate.service.js';
import { AllocateRoomDto } from './dto/allocate-room.dto.js';
import { TransferRoomDto } from './dto/transfer-room.dto.js';
import { BulkImportDto } from './dto/bulk-import-preview.dto.js';
import type { Response } from 'express';
import {
  parseCsvFile,
  parseXlsxFile,
  buildCsvBuffer,
  buildXlsxBuffer,
  ImportResult,
} from '../import-export/import-export.service.js';
import { runSql, runInTx } from '../prisma/db-queries.js';
import { randomUUID } from 'crypto';

@ApiTags('Allocations')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('allocations')
export class AllocationsController {
  constructor(
    private readonly service: AllocationsService,
    private readonly autoAllocate: AutoAllocateService,
  ) {}

  @Roles('ADMIN', 'SUPERVISOR')
  @Post()
  allocate(
    @Body() dto: AllocateRoomDto,
    @Req() req: { user: { userId: string; role: UserRole } },
  ) {
    return this.service.allocate(dto, req.user);
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Post('transfer')
  transfer(
    @Body() dto: TransferRoomDto,
    @Req() req: { user: { userId: string; role: UserRole } },
  ) {
    return this.service.transfer(dto, req.user);
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Post('import')
  importBatch(@Body() dto: BulkImportDto, @Req() req: { user: { userId: string } }) {
    return this.service.importBatch(dto, req.user.userId);
  }

  @Roles('STUDENT', 'ADMIN', 'SUPERVISOR')
  @Get('me')
  myAllocation(@Req() req: { user?: { sub?: string; id?: string; userId?: string; role?: UserRole } }) {
    const userId = req.user?.userId ?? req.user?.sub ?? req.user?.id ?? req.user?.userId ?? '';
    return this.service.getMyAllocation(userId);
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Get('summary')
  @ApiQuery({ name: 'academicYearId', required: false })
  summary(
    @Query('academicYearId') academicYearId: string | undefined,
    @Req() req: { user: { userId: string; role: UserRole } },
  ) {
    return this.service.summary(academicYearId, req.user);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'STUDENT')
  @Get('students/:studentId/history')
  history(@Param('studentId') studentId: string, @Req() req: { user: { userId: string; role: UserRole } }) {
    return this.service.history(studentId, req.user);
  }

  @Post('import/xlsx')
  @Roles('ADMIN', 'SUPERVISOR')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async importAllocationsXlsx(
    @Req() req: { user: { userId: string; role: UserRole } },
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<ImportResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.importAllocations(file.buffer, 'xlsx', req.user);
  }

  @Post('import/csv')
  @Roles('ADMIN', 'SUPERVISOR')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async importAllocationsCsv(
    @Req() req: { user: { userId: string; role: UserRole } },
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<ImportResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.importAllocations(file.buffer, 'csv', req.user);
  }

  @Get('export/xlsx')
  @Roles('ADMIN', 'SUPERVISOR', 'STUDENT')
  async exportAllocationsXlsx(
    @Req() req: { user: { userId: string; role: UserRole } },
    @Res() res: Response,
  ) {
    const isStudent = req.user.role === 'STUDENT';
    let query: string;
    let params: unknown[] = [];
    if (isStudent) {
      query = `SELECT s.student_id, s.full_name, b.code AS building_code,
                      r.room_number, bd.bed_number, a.status, a.allocated_at
               FROM allocations a
               INNER JOIN students s ON s.id = a.student_id
               LEFT JOIN beds bd ON bd.id = a.bed_id
               LEFT JOIN rooms r ON r.id = bd.room_id
               LEFT JOIN floors f ON f.id = r.floor_id
               LEFT JOIN buildings b ON b.id = f.building_id
               WHERE s.user_id = $1
               ORDER BY a.allocated_at DESC`;
      params = [req.user.userId];
    } else if (req.user.role === 'SUPERVISOR') {
      query = `SELECT s.student_id, s.full_name, b.code AS building_code,
                      r.room_number, bd.bed_number, a.status, a.allocated_at
               FROM allocations a
               INNER JOIN students s ON s.id = a.student_id
               INNER JOIN beds bd ON bd.id = a.bed_id
               INNER JOIN rooms r ON r.id = bd.room_id
               INNER JOIN floors f ON f.id = r.floor_id
               INNER JOIN buildings b ON b.id = f.building_id
               WHERE EXISTS (
                 SELECT 1 FROM supervisor_building_assignments sba
                 WHERE sba.supervisor_id = $1
                   AND sba.building_id = b.id
                   AND sba.is_active = TRUE
               )
               ORDER BY a.allocated_at DESC`;
      params = [req.user.userId];
    } else {
      query = `SELECT s.student_id, s.full_name, b.code AS building_code,
                      r.room_number, bd.bed_number, a.status, a.allocated_at
               FROM allocations a
               INNER JOIN students s ON s.id = a.student_id
               LEFT JOIN beds bd ON bd.id = a.bed_id
               LEFT JOIN rooms r ON r.id = bd.room_id
               LEFT JOIN floors f ON f.id = r.floor_id
               LEFT JOIN buildings b ON b.id = f.building_id
               ORDER BY a.allocated_at DESC`;
    }
    const rows = await runSql(query, params);
    const buffer = await buildXlsxBuffer('Allocations', [
      'student_id', 'full_name', 'building_code', 'room_number',
      'bed_number', 'status', 'allocated_at',
    ], rows);
    res.set({
      'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="allocations.xlsx"',
    });
    res.send(buffer);
  }

  @Get('export/csv')
  @Roles('ADMIN', 'SUPERVISOR', 'STUDENT')
  async exportAllocationsCsv(
    @Req() req: { user: { userId: string; role: UserRole } },
    @Res() res: Response,
  ) {
    const isStudent = req.user.role === 'STUDENT';
    let query: string;
    let params: unknown[] = [];
    if (isStudent) {
      query = `SELECT s.student_id, s.full_name, b.code AS building_code,
                      r.room_number, bd.bed_number, a.status, a.allocated_at
               FROM allocations a
               INNER JOIN students s ON s.id = a.student_id
               LEFT JOIN beds bd ON bd.id = a.bed_id
               LEFT JOIN rooms r ON r.id = bd.room_id
               LEFT JOIN floors f ON f.id = r.floor_id
               LEFT JOIN buildings b ON b.id = f.building_id
               WHERE s.user_id = $1
               ORDER BY a.allocated_at DESC`;
      params = [req.user.userId];
    } else if (req.user.role === 'SUPERVISOR') {
      query = `SELECT s.student_id, s.full_name, b.code AS building_code,
                      r.room_number, bd.bed_number, a.status, a.allocated_at
               FROM allocations a
               INNER JOIN students s ON s.id = a.student_id
               INNER JOIN beds bd ON bd.id = a.bed_id
               INNER JOIN rooms r ON r.id = bd.room_id
               INNER JOIN floors f ON f.id = r.floor_id
               INNER JOIN buildings b ON b.id = f.building_id
               WHERE EXISTS (
                 SELECT 1 FROM supervisor_building_assignments sba
                 WHERE sba.supervisor_id = $1
                   AND sba.building_id = b.id
                   AND sba.is_active = TRUE
               )
               ORDER BY a.allocated_at DESC`;
      params = [req.user.userId];
    } else {
      query = `SELECT s.student_id, s.full_name, b.code AS building_code,
                      r.room_number, bd.bed_number, a.status, a.allocated_at
               FROM allocations a
               INNER JOIN students s ON s.id = a.student_id
               LEFT JOIN beds bd ON bd.id = a.bed_id
               LEFT JOIN rooms r ON r.id = bd.room_id
               LEFT JOIN floors f ON f.id = r.floor_id
               LEFT JOIN buildings b ON b.id = f.building_id
               ORDER BY a.allocated_at DESC`;
    }
    const rows = await runSql(query, params);
    const buffer = buildCsvBuffer([
      'student_id', 'full_name', 'building_code', 'room_number',
      'bed_number', 'status', 'allocated_at',
    ], rows);
    res.set({
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': 'attachment; filename="allocations.csv"',
    });
    res.send(buffer);
  }

  private async importAllocations(
    buffer: Buffer,
    format: 'xlsx' | 'csv',
    user: { userId: string; role: UserRole },
  ): Promise<ImportResult> {
    const rows = format === 'xlsx'
      ? await parseXlsxFile(buffer)
      : parseCsvFile(buffer);

    const batchId = randomUUID();
    const results: ImportResult['rows'] = [];
    let successCount = 0;
    let failedCount = 0;

    const requiredCols = ['student_id', 'building', 'room_number', 'bed_number'];
    const first = rows[0];
    if (!first) {
      throw new BadRequestException('File contains no data rows');
    }
    const missing = requiredCols.filter(
      (c) => !(c in first) || first[c] == null,
    );
    if (missing.length > 0) {
      throw new BadRequestException(
        `Missing required columns: ${missing.join(', ')}`,
      );
    }

    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      const rowNumber = i + 2;
      try {
        const studentId = String(row['student_id'] ?? '').trim();
        const buildingCode = String(row['building'] ?? '').trim();
        const roomNumber = String(row['room_number'] ?? '').trim();
        const bedNumber = String(row['bed_number'] ?? '').trim();
        const status = row['status'] ? String(row['status']).trim() : 'ACTIVE';

        if (!studentId || !buildingCode || !roomNumber || !bedNumber) {
          throw new Error('student_id, building, room_number, and bed_number are required');
        }

        // Resolve student
        const studentRows = await runSql(
          `SELECT id, user_id FROM students WHERE student_id = $1 LIMIT 1`,
          [studentId],
        );
        if (!studentRows[0]) {
          throw new Error(`Student '${studentId}' not found`);
        }
        const studentDbId = String(studentRows[0]['id']);

        // Student ownership check
        if (user.role === 'STUDENT' && String(studentRows[0]['user_id']) !== user.userId) {
          throw new Error('Cannot allocate for another student');
        }

        // Resolve building
        const buildingRows = await runSql(
          `SELECT id FROM buildings WHERE code = $1 LIMIT 1`,
          [buildingCode],
        );
        if (!buildingRows[0]) {
          throw new Error(`Building '${buildingCode}' not found`);
        }
        const buildingId = String(buildingRows[0]['id']);

        // Supervisor building scope
        if (user.role === 'SUPERVISOR') {
          const assignRows = await runSql(
            `SELECT id FROM supervisor_building_assignments
             WHERE supervisor_id = $1 AND building_id = $2 AND is_active = TRUE LIMIT 1`,
            [user.userId, buildingId],
          );
          if (!assignRows[0]) {
            throw new Error(`Not assigned to building '${buildingCode}'`);
          }
        }

        // Resolve room in building
        const roomRows = await runSql(
          `SELECT r.id FROM rooms r
           INNER JOIN floors f ON f.id = r.floor_id
           WHERE r.room_number = $1 AND f.building_id = $2 LIMIT 1`,
          [roomNumber, buildingId],
        );
        if (!roomRows[0]) {
          throw new Error(`Room '${roomNumber}' not found in building '${buildingCode}'`);
        }
        const roomId = String(roomRows[0]['id']);

        // Resolve bed in room
        const bedRows = await runSql(
          `SELECT id, status FROM beds WHERE room_id = $1 AND bed_number = $2 LIMIT 1`,
          [roomId, bedNumber],
        );
        if (!bedRows[0]) {
          throw new Error(`Bed '${bedNumber}' not found in room '${roomNumber}'`);
        }
        const bedId = String(bedRows[0]['id']);
        if (String(bedRows[0]['status']) !== 'AVAILABLE') {
          throw new Error(`Bed '${bedNumber}' is not available`);
        }

        // Resolve academic year
        const yearRows = await runSql(
          `SELECT id FROM academic_years WHERE is_current = TRUE ORDER BY start_date DESC LIMIT 1`,
        );
        if (!yearRows[0]) {
          throw new Error('No active academic year found');
        }
        const academicYearId = String(yearRows[0]['id']);

        // Check duplicate active allocation
        const existing = await runSql(
          `SELECT id FROM allocations WHERE student_id = $1 AND academic_year_id = $2 AND status = 'ACTIVE' LIMIT 1`,
          [studentDbId, academicYearId],
        );
        if (existing.length > 0) {
          throw new Error(`Student '${studentId}' already has an active allocation`);
        }

        await runInTx(async (txRun) => {
          // Lock the student first. This serializes concurrent imports
          // targeting the same student, even when they choose different beds.
          const lockedStudent = await txRun(
            `SELECT id FROM students WHERE id = $1 FOR UPDATE`,
            [studentDbId],
          );

          if (!lockedStudent[0]) {
            throw new Error(`Student '${studentId}' no longer exists`);
          }

          // Lock and revalidate the bed and its actual building inside
          // the transaction; do not trust the earlier lookup.
          const lockedBed = await txRun(
            `SELECT bd.id, bd.status, f.building_id
             FROM beds bd
             INNER JOIN rooms r ON r.id = bd.room_id
             INNER JOIN floors f ON f.id = r.floor_id
             WHERE bd.id = $1
             FOR UPDATE OF bd`,
            [bedId],
          );

          if (!lockedBed[0]) {
            throw new Error(`Bed '${bedNumber}' no longer exists`);
          }

          if (String(lockedBed[0]['status']) !== 'AVAILABLE') {
            throw new Error(`Bed '${bedNumber}' is no longer available`);
          }

          // Recheck the supervisor's assignment while the transaction
          // is active, and hold a shared lock on that assignment.
          if (user.role === 'SUPERVISOR') {
            const assignment = await txRun(
              `SELECT id
               FROM supervisor_building_assignments
               WHERE supervisor_id = $1
                 AND building_id = $2
                 AND is_active = TRUE
               LIMIT 1
               FOR SHARE`,
              [user.userId, String(lockedBed[0]['building_id'])],
            );

            if (!assignment[0]) {
              throw new Error(
                `Not assigned to building '${buildingCode}'`,
              );
            }
          }

          // Recheck active allocation after obtaining the student lock.
          const activeAllocation = await txRun(
            `SELECT id
             FROM allocations
             WHERE student_id = $1
               AND academic_year_id = $2
               AND status = 'ACTIVE'
             LIMIT 1`,
            [studentDbId, academicYearId],
          );

          if (activeAllocation.length > 0) {
            throw new Error(
              `Student '${studentId}' already has an active allocation`,
            );
          }

          await txRun(
            `INSERT INTO allocations
               (student_id, bed_id, academic_year_id, status, notes)
             VALUES ($1, $2, $3, 'ACTIVE', $4)
             RETURNING id`,
            [studentDbId, bedId, academicYearId, `Imported via ${format}`],
          );

          await txRun(
            `UPDATE beds SET status = 'OCCUPIED'
             WHERE id = $1 AND status = 'AVAILABLE'`,
            [bedId],
          );
        });

        results.push({
          rowNumber,
          isSuccess: true,
          data: { studentId, buildingCode, roomNumber, bedNumber },
        });
        successCount++;
      } catch (e) {
        results.push({
          rowNumber,
          isSuccess: false,
          errorMessage: e instanceof Error ? e.message : String(e),
        });
        failedCount++;
      }
    }

    return {
      totalRows: rows.length,
      successCount,
      failedCount,
      batchId,
      status:
        failedCount === 0
          ? 'COMPLETED'
          : successCount === 0
            ? 'FAILED'
            : 'PARTIAL',
      rows: results,
    };
  }

  @Post('auto-allocate/xlsx')
  @Roles('ADMIN')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async autoAllocateXlsx(
    @Req() req: { user: { userId: string } },
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<AutoAllocateResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.autoAllocate.autoAllocate(file.buffer, 'xlsx', req.user.userId);
  }

  @Post('auto-allocate/csv')
  @Roles('ADMIN')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async autoAllocateCsv(
    @Req() req: { user: { userId: string } },
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<AutoAllocateResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.autoAllocate.autoAllocate(file.buffer, 'csv', req.user.userId);
  }

  @Get('auto-allocate/report/xlsx')
  @Roles('ADMIN')
  async autoAllocateReportXlsx(
    @Query('batchId') batchId: string,
    @Res() res: Response,
  ) {
    const result = await this.autoAllocate.getReport(batchId);
    const buffer = await this.autoAllocate.buildReportXlsx(result);
    res.set({
      'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="auto-allocation-report.xlsx"',
    });
    res.send(buffer);
  }
}
