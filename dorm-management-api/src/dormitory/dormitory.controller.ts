import { BadRequestException, 
  Body,
  Controller,
  Get,
  Param,
  Patch,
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
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { DormitoryService } from './dormitory.service.js';
import { CreateBuildingDto } from './dto/create-building.dto.js';
import { CreateFloorDto } from './dto/create-floor.dto.js';
import { CreateRoomDto } from './dto/create-room.dto.js';
import { CreateBedDto } from './dto/create-bed.dto.js';
import type { Response } from 'express';
import { 
  parseCsvFile,
  parseXlsxFile,
  buildCsvBuffer,
  buildXlsxBuffer,
  ImportResult,
} from '../import-export/import-export.service.js';
import { runSql } from '../prisma/db-queries.js';
import { randomUUID } from 'crypto';

@ApiTags('Dormitory')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('dormitory')
export class DormitoryController {
  constructor(private readonly service: DormitoryService) {}

  @Roles('ADMIN')
  @Post('buildings')
  createBuilding(@Body() dto: CreateBuildingDto) {
    return this.service.createBuilding(dto);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'PROCTOR')
  @Get('buildings')
  listBuildings(@Req() req: { user: { userId: string; role: string } }) {
    return this.service.listBuildings(req.user.userId, req.user.role);
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Post('floors')
  createFloor(
    @Body() dto: CreateFloorDto,
    @Req() req: { user: { userId: string; role: string } },
  ) {
    return this.service.createFloor(dto, req.user.userId, req.user.role);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'PROCTOR')
  @Get('rooms')
  listRooms(@Req() req: { user: { userId: string; role: string } }) {
    return this.service.listRooms(req.user.userId, req.user.role);
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Post('rooms')
  createRoom(
    @Body() dto: CreateRoomDto,
    @Req() req: { user: { userId: string; role: string } },
  ) {
    return this.service.createRoom(dto, req.user.userId, req.user.role);
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Post('beds')
  createBed(
    @Body() dto: CreateBedDto,
    @Req() req: { user: { userId: string; role: string } },
  ) {
    return this.service.createBed(dto, req.user.userId, req.user.role);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'PROCTOR')
  @Get('availability')
  @ApiQuery({ name: 'buildingId', required: false })
  availability(
    @Query('buildingId') buildingId: string | undefined,
    @Req() req: { user: { userId: string; role: string } },
  ) {
    return this.service.availabilitySummary(
      buildingId, req.user.userId, req.user.role,
    );
  }

  @Roles('ADMIN', 'SUPERVISOR')
  @Patch('beds/:bedId/status')
  updateBedStatus(
    @Param('bedId') bedId: string,
    @Body() body: { status: 'AVAILABLE' | 'OCCUPIED' | 'MAINTENANCE' | 'RESERVED' },
    @Req() req: { user: { userId: string; role: string } },
  ) {
    return this.service.updateBedStatus(
      bedId, body.status, req.user.userId, req.user.role,
    );
  }

  @Post('buildings/import/xlsx')
  @Roles('ADMIN')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async importBuildingsXlsx(
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<ImportResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.importDormitory(file.buffer, 'xlsx');
  }

  @Post('buildings/import/csv')
  @Roles('ADMIN')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async importBuildingsCsv(
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<ImportResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.importDormitory(file.buffer, 'csv');
  }

  @Get('buildings/export/xlsx')
  @Roles('ADMIN', 'SUPERVISOR')
  async exportBuildingsXlsx(
    @Res() res: Response,
    @Req() req: { user: { userId: string; role: string } },
  ) {
    const scope = req.user.role === 'SUPERVISOR'
      ? `WHERE EXISTS (
           SELECT 1 FROM supervisor_building_assignments sba
           WHERE sba.supervisor_id = $1::uuid
             AND sba.building_id = b.id
             AND sba.is_active = TRUE
         )`
      : '';

    const rows = await runSql(
      `SELECT b.name, b.code, b.gender,
              COUNT(DISTINCT f.id)::int AS floor_count,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS bed_count
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${scope}
       GROUP BY b.id, b.name, b.code, b.gender
       ORDER BY b.code ASC`,
      req.user.role === 'SUPERVISOR' ? [req.user.userId] : [],
    );

    const buffer = await buildXlsxBuffer('Buildings', [
      'name', 'code', 'gender', 'floor_count', 'room_count', 'bed_count',
    ], rows);

    res.set({
      'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="buildings.xlsx"',
    });
    res.send(buffer);
  }

  @Get('buildings/export/csv')
  @Roles('ADMIN', 'SUPERVISOR')
  async exportBuildingsCsv(
    @Res() res: Response,
    @Req() req: { user: { userId: string; role: string } },
  ) {
    const scope = req.user.role === 'SUPERVISOR'
      ? `WHERE EXISTS (
           SELECT 1 FROM supervisor_building_assignments sba
           WHERE sba.supervisor_id = $1::uuid
             AND sba.building_id = b.id
             AND sba.is_active = TRUE
         )`
      : '';

    const rows = await runSql(
      `SELECT b.name, b.code, b.gender,
              COUNT(DISTINCT f.id)::int AS floor_count,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS bed_count
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${scope}
       GROUP BY b.id, b.name, b.code, b.gender
       ORDER BY b.code ASC`,
      req.user.role === 'SUPERVISOR' ? [req.user.userId] : [],
    );

    const buffer = buildCsvBuffer([
      'name', 'code', 'gender', 'floor_count', 'room_count', 'bed_count',
    ], rows);

    res.set({
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': 'attachment; filename="buildings.csv"',
    });
    res.send(buffer);
  }

  private async importDormitory(
    buffer: Buffer,
    format: 'xlsx' | 'csv',
  ): Promise<ImportResult> {
    const rows = format === 'xlsx'
      ? await parseXlsxFile(buffer)
      : parseCsvFile(buffer);

    const batchId = randomUUID();
    const results: ImportResult['rows'] = [];
    let successCount = 0;
    let failedCount = 0;

    const requiredCols = ['name', 'code'];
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
        const name = String(row['name'] ?? '').trim();
        const code = String(row['code'] ?? '').trim();
        const gender = row['gender'] ? String(row['gender']).trim() : null;

        if (!name || !code) {
          throw new Error('name and code are required');
        }

        await runSql(
          `INSERT INTO buildings (name, code, gender)
           VALUES ($1, $2, $3)
           ON CONFLICT (code) DO UPDATE
             SET name = EXCLUDED.name,
                 gender = COALESCE(EXCLUDED.gender, buildings.gender)
           RETURNING id`,
          [name, code, gender],
        );

        results.push({ rowNumber, isSuccess: true, data: { name, code } });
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
}
