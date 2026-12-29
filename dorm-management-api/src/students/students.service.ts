import { ConflictException, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateStudentDto } from './dto/create-student.dto.js';

export interface StudentQuery {
  search?: string;
  departmentId?: string;
  yearOfStudy?: number;
  page?: number;
  limit?: number;
}

@Injectable()
export class StudentsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async create(dto: CreateStudentDto) {
    void this.db;
    const existing = await runSql(
      `SELECT id FROM students WHERE student_id = $1 LIMIT 1`,
      [dto.studentId.trim()],
    );
    if (existing.length > 0) {
      throw new ConflictException(`Student ${dto.studentId} already exists`);
    }

    const rows = await runSql(
      `INSERT INTO students (
         student_id, full_name, phone, department_id, academic_year_id,
         year_of_study, gender, photo_url
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
       RETURNING id, student_id, full_name, phone, department_id, academic_year_id,
                 year_of_study, gender, photo_url, qr_code_token, created_at`,
      [
        dto.studentId.trim(),
        dto.fullName.trim(),
        dto.phone ?? null,
        dto.departmentId,
        dto.academicYearId,
        dto.yearOfStudy,
        dto.gender,
        dto.photoUrl ?? null,
      ],
    );

    return rows[0] ?? { studentId: dto.studentId };
  }

  async findAll(query: StudentQuery) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(100, Math.max(1, query.limit ?? 20));
    const offset = (page - 1) * limit;

    const conditions: string[] = [];
    const params: unknown[] = [];

    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      conditions.push(
        `(student_id ILIKE $${params.length} OR full_name ILIKE $${params.length})`,
      );
    }
    if (query.departmentId) {
      params.push(query.departmentId);
      conditions.push(`department_id = $${params.length}`);
    }
    if (query.yearOfStudy) {
      params.push(query.yearOfStudy);
      conditions.push(`year_of_study = $${params.length}`);
    }

    const whereClause = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';

    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total FROM students ${whereClause}`,
      params,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);

    const dataParams = [...params, limit, offset];
    const items = await runSql(
      `SELECT id, student_id, full_name, phone, department_id, academic_year_id,
              year_of_study, gender, photo_url, qr_code_token, created_at
       FROM students
       ${whereClause}
       ORDER BY created_at DESC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );

    return { items, total, page, limit };
  }

  async findOne(id: string) {
    const rows = await runSql(
      `SELECT id, student_id, full_name, phone, department_id, academic_year_id,
              year_of_study, gender, photo_url, qr_code_token, created_at
       FROM students
       WHERE id = $1
       LIMIT 1`,
      [id],
    );
    if (!rows[0]) throw new NotFoundException('Student not found');
    return rows[0];
  }

  async history(id: string) {
    await this.findOne(id);
    const allocations = await runSql(
      `SELECT id, bed_id, academic_year_id, status, notes, allocated_at, released_at
       FROM allocations
       WHERE student_id = $1
       ORDER BY allocated_at DESC`,
      [id],
    );
    return {
      studentId: id,
      allocations,
      attendances: [],
      leaves: [],
      clearances: [],
    };
  }
}
