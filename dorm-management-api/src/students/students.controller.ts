import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  NotFoundException,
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
import { diskStorage } from 'multer';
import { extname, join } from 'path';
import { mkdirSync } from 'fs';
import { randomUUID } from 'crypto';
import type { Request } from 'express';
import type { Response } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { StudentsService } from './students.service.js';
import { CreateStudentDto } from './dto/create-student.dto.js';
import { UpdateStudentDto } from './dto/update-student.dto.js';
import { runSql } from '../prisma/db-queries.js';
import {
  parseCsvFile,
  parseXlsxFile,
  buildCsvBuffer,
  buildXlsxBuffer,
  ImportResult,
} from '../import-export/import-export.service.js';

type UploadedPhoto = {
  filename: string;
  mimetype: string;
  originalname: string;
  size: number;
};

type StudentPhotoRow = {
  id: string;
  photo_url: string;
};

const ALLOWED_MIME = new Map<string, string>([
  ['image/jpeg', '.jpg'],
  ['image/png', '.png'],
  ['image/webp', '.webp'],
]);

const studentPhotoStorage = diskStorage({
  destination: (_req, _file, cb) => {
    const dir = join(process.cwd(), 'uploads', 'students');
    mkdirSync(dir, { recursive: true });
    cb(null, dir);
  },
  filename: (_req, file, cb) => {
    const ext =
      ALLOWED_MIME.get(file.mimetype) ?? extname(file.originalname).toLowerCase();
    cb(null, `${randomUUID()}${ext}`);
  },
});

const photoUploadOptions = {
  storage: studentPhotoStorage,
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (
    _req: Request,
    file: Express.Multer.File,
    cb: (error: Error | null, acceptFile: boolean) => void,
  ) => {
    if (!ALLOWED_MIME.has(file.mimetype)) {
      return cb(
        new BadRequestException('Only JPEG, PNG, or WebP images are allowed'),
        false,
      );
    }
    cb(null, true);
  },
};

@Controller('students')
@UseGuards(JwtAuthGuard, RolesGuard)
export class StudentsController {
  constructor(private readonly studentsService: StudentsService) {}

  @Get()
  @Roles('ADMIN', 'SUPERVISOR', 'PROCTOR')
  async listStudents(
    @Req() req: { user: { userId: string; role: string } },
    @Query('search') search?: string,
    @Query('departmentId') departmentId?: string,
    @Query('yearOfStudy') yearOfStudy?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    if (req.user.role === 'PROCTOR') {
      const parsedPage = page === undefined ? 1 : Number(page);
      const parsedLimit = limit === undefined ? 20 : Number(limit);
      if (
        !Number.isInteger(parsedPage) || parsedPage < 1 ||
        !Number.isInteger(parsedLimit) || parsedLimit < 1
      ) {
        throw new BadRequestException('page and limit must be positive integers');
      }
      return this.studentsService.findAssignedToProctor(req.user.userId, {
        search,
        page: parsedPage,
        limit: parsedLimit,
      });
    }
    return this.studentsService.findAll({
      search,
      departmentId,
      yearOfStudy: yearOfStudy ? Number(yearOfStudy) : undefined,
      page: page ? Number(page) : undefined,
      limit: limit ? Number(limit) : undefined,
    });
  }

  @Post()
  @Roles('ADMIN', 'SUPERVISOR')
  async createStudent(@Body() dto: CreateStudentDto) {
    return this.studentsService.create(dto);
  }

  @Get(':id')
  @Roles('ADMIN', 'SUPERVISOR', 'PROCTOR')
  async getStudent(@Param('id') id: string) {
    return this.studentsService.findOne(id);
  }

  @Get(':id/history')
  @Roles('ADMIN', 'SUPERVISOR')
  async studentHistory(@Param('id') id: string) {
    return this.studentsService.history(id);
  }

  @Patch(':id')
  @Roles('ADMIN', 'SUPERVISOR')
  async updateStudent(
    @Param('id') id: string,
    @Body() dto: UpdateStudentDto,
  ) {
    return this.studentsService.update(id, dto);
  }

  @Delete(':id')
  @Roles('ADMIN')
  async deleteStudent(@Param('id') id: string) {
    return this.studentsService.remove(id);
  }

  @Get('assigned')
  @Roles('PROCTOR')
  async listAssignedStudents(
    @Req() req: { user: { userId: string } },
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    const parsedPage = page === undefined ? 1 : Number(page);
    const parsedLimit = limit === undefined ? 20 : Number(limit);

    if (
      !Number.isInteger(parsedPage) || parsedPage < 1 ||
      !Number.isInteger(parsedLimit) || parsedLimit < 1
    ) {
      throw new BadRequestException('page and limit must be positive integers');
    }

    return this.studentsService.findAssignedToProctor(req.user.userId, {
      search,
      page: parsedPage,
      limit: parsedLimit,
    });
  }

  @Post('me/photo')
  @Roles('STUDENT', 'ADMIN')
  @UseInterceptors(FileInterceptor('photo', photoUploadOptions))
  async uploadMyPhoto(
    @Req() req: { user: { userId: string; role: string } },
    @UploadedFile() file?: UploadedPhoto,
  ) {
    if (!file) {
      throw new BadRequestException('Missing photo file field');
    }

    const photoUrl = `/uploads/students/${file.filename}`;
    const rows = (await runSql(
      `UPDATE students
       SET photo_url = $1
       WHERE user_id = $2
       RETURNING id, photo_url`,
      [photoUrl, req.user.userId],
    )) as StudentPhotoRow[];

    if (!rows.length) {
      throw new NotFoundException('Student profile is not linked to this account');
    }

    return {
      studentId: rows[0].id,
      photoUrl: rows[0].photo_url,
    };
  }

  @Post(':id/photo')
  @Roles('ADMIN', 'SUPERVISOR')
  @UseInterceptors(FileInterceptor('photo', photoUploadOptions))
  async uploadStudentPhoto(
    @Param('id') id: string,
    @UploadedFile() file?: UploadedPhoto,
  ) {
    if (!file) {
      throw new BadRequestException('Missing photo file field');
    }

    const photoUrl = `/uploads/students/${file.filename}`;
    const rows = (await runSql(
      `UPDATE students
       SET photo_url = $1
       WHERE id = $2
       RETURNING id, photo_url`,
      [photoUrl, id],
    )) as StudentPhotoRow[];

    if (!rows.length) {
      throw new NotFoundException('Student not found');
    }

    return {
      studentId: rows[0].id,
      photoUrl: rows[0].photo_url,
    };
  }

  @Post('import/xlsx')
  @Roles('ADMIN')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async importStudentsXlsx(
    @Req() req: { user: { userId: string } },
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<ImportResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.importStudents(file.buffer, 'xlsx', req.user.userId);
  }

  @Post('import/csv')
  @Roles('ADMIN')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async importStudentsCsv(
    @Req() req: { user: { userId: string } },
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<ImportResult> {
    if (!file) throw new BadRequestException('Missing file');
    return this.importStudents(file.buffer, 'csv', req.user.userId);
  }

  @Get('export/xlsx')
  @Roles('ADMIN', 'SUPERVISOR')
  async exportStudentsXlsx(@Res() res: Response) {
    const rows = await runSql(
      `SELECT s.student_id, s.full_name, s.phone, d.name AS department,
              s.year_of_study, s.gender, s.status, s.created_at
       FROM students s
       LEFT JOIN departments d ON d.id = s.department_id
       ORDER BY s.created_at DESC`,
    );
    const buffer = await buildXlsxBuffer('Students', [
      'student_id', 'full_name', 'phone', 'department',
      'year_of_study', 'gender', 'status', 'created_at',
    ], rows);
    res.set({
      'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="students.xlsx"',
    });
    res.send(buffer);
  }

  @Get('export/csv')
  @Roles('ADMIN', 'SUPERVISOR')
  async exportStudentsCsv(@Res() res: Response) {
    const rows = await runSql(
      `SELECT s.student_id, s.full_name, s.phone, d.name AS department,
              s.year_of_study, s.gender, s.status, s.created_at
       FROM students s
       LEFT JOIN departments d ON d.id = s.department_id
       ORDER BY s.created_at DESC`,
    );
    const buffer = buildCsvBuffer([
      'student_id', 'full_name', 'phone', 'department',
      'year_of_study', 'gender', 'status', 'created_at',
    ], rows);
    res.set({
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': 'attachment; filename="students.csv"',
    });
    res.send(buffer);
  }

  private async importStudents(
    buffer: Buffer,
    format: 'xlsx' | 'csv',
    uploadedById: string,
  ): Promise<ImportResult> {
    const rows = format === 'xlsx'
      ? await parseXlsxFile(buffer)
      : parseCsvFile(buffer);

    const batchId = randomUUID();
    const results: ImportResult['rows'] = [];
    let successCount = 0;
    let failedCount = 0;

    const requiredCols = ['student_id', 'full_name', 'year_of_study'];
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
        const fullName = String(row['full_name'] ?? '').trim();
        const phone = row['phone'] ? String(row['phone']).trim() : null;
        const department = row['department']
          ? String(row['department']).trim()
          : null;
        const yearOfStudy = Number(row['year_of_study']);
        const gender = row['gender'] ? String(row['gender']).trim() : 'MALE';
        const status = row['status'] ? String(row['status']).trim() : 'ACTIVE';

        if (!studentId || !fullName) {
          throw new Error('student_id and full_name are required');
        }
        if (
          !Number.isInteger(yearOfStudy) ||
          yearOfStudy < 1 ||
          yearOfStudy > 8
        ) {
          throw new Error('year_of_study must be an integer between 1 and 8');
        }
        if (gender && !['MALE', 'FEMALE'].includes(gender)) {
          throw new Error("gender must be 'MALE' or 'FEMALE'");
        }

        await this.requireUniqueStudentId(studentId, rowNumber);

        let departmentId = null;
        if (department) {
          const deptRows = await runSql(
            `SELECT id FROM departments WHERE UPPER(code) = UPPER($1) OR LOWER(name) = LOWER($1) LIMIT 1`,
            [department],
          );
          if (!deptRows[0]) {
            throw new Error(`Department '${department}' not found`);
          }
          departmentId = String(deptRows[0]['id']);
        }

        let academicYearId = null;
        const yearRows = await runSql(
          `SELECT id FROM academic_years WHERE is_current = TRUE ORDER BY start_date DESC LIMIT 1`,
        );
        if (yearRows[0]) academicYearId = String(yearRows[0]['id']);

        await runSql(
          `INSERT INTO students (
             student_id, full_name, phone, department_id, academic_year_id,
             year_of_study, gender, status
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
           RETURNING id`,
          [
            studentId,
            fullName,
            phone,
            departmentId,
            academicYearId,
            yearOfStudy,
            gender,
            status,
          ],
        );

        results.push({ rowNumber, isSuccess: true, data: { studentId, fullName } });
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

    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'BULK_IMPORT', 'students', $2, $3::jsonb)`,
      [
        uploadedById,
        batchId,
        JSON.stringify({
          format,
          totalRows: rows.length,
          successCount,
          failedCount,
        }),
      ],
    );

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

  private async requireUniqueStudentId(
    studentId: string,
    rowNumber: number,
  ): Promise<void> {
    const rows = await runSql(
      `SELECT id FROM students WHERE student_id = $1 LIMIT 1`,
      [studentId],
    );
    if (rows.length > 0) {
      throw new BadRequestException(
        `Row ${rowNumber}: Duplicate student_id '${studentId}' already exists`,
      );
    }
  }
}
