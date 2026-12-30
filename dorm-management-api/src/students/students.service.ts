import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateStudentDto } from './dto/create-student.dto.js';
import { UpdateStudentDto } from './dto/update-student.dto.js';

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

    let departmentId = dto.departmentId ?? null;
    if (!departmentId && dto.department?.trim()) {
      const departments = await runSql(
        `SELECT id FROM departments
         WHERE UPPER(code) = UPPER($1) OR LOWER(name) = LOWER($1)
         LIMIT 1`,
        [dto.department.trim()],
      );
      if (!departments[0]) {
        throw new BadRequestException(`Department '${dto.department}' not found`);
      }
      departmentId = String(departments[0]['id']);
    }
    if (!departmentId) {
      throw new BadRequestException('A department is required');
    }

    let academicYearId = dto.academicYearId ?? null;
    if (!academicYearId) {
      const years = await runSql(
        `SELECT id FROM academic_years
         WHERE is_current = TRUE
         ORDER BY start_date DESC
         LIMIT 1`,
      );
      if (!years[0]) {
        const anyYears = await runSql(
          `SELECT id FROM academic_years ORDER BY start_date DESC LIMIT 1`,
        );
        academicYearId = anyYears[0] ? String(anyYears[0]['id']) : null;
      } else {
        academicYearId = String(years[0]['id']);
      }
    }
    if (!academicYearId) {
      throw new BadRequestException('An academic year is required');
    }

    const rows = await runSql(
      `INSERT INTO students (
         student_id, full_name, phone, department_id, academic_year_id,
         year_of_study, gender, photo_url, status
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
       RETURNING id, student_id, full_name, phone, department_id, academic_year_id,
                 year_of_study, gender, photo_url, qr_code_token, status, created_at`,
      [
        dto.studentId.trim(),
        dto.fullName.trim(),
        dto.phone ?? null,
        departmentId,
        academicYearId,
        dto.yearOfStudy,
        dto.gender ?? 'MALE',
        dto.photoUrl ?? null,
        dto.status?.trim() || 'Active',
      ],
    );

    const created = rows[0];
    if (!created) {
      throw new ConflictException(`Student ${dto.studentId} already exists`);
    }

    const enriched = await runSql(
      `SELECT s.id, s.student_id, s.full_name, s.phone, s.department_id,
              d.name AS department, s.academic_year_id, s.year_of_study, s.gender,
              s.photo_url, s.qr_code_token, s.status, s.created_at
       FROM students s
       INNER JOIN departments d ON d.id = s.department_id
       WHERE s.id = $1
       LIMIT 1`,
      [created['id']],
    );

    return enriched[0] ?? created;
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
      `SELECT s.id, s.student_id, s.full_name, s.phone, s.department_id,
              d.name AS department, s.academic_year_id,
              s.year_of_study, s.gender, s.photo_url, s.qr_code_token,
              s.status, s.created_at,
              (SELECT r.room_number FROM allocations a
                 INNER JOIN beds bd ON bd.id = a.bed_id
                 INNER JOIN rooms r ON r.id = bd.room_id
               WHERE a.student_id = s.id AND a.status = 'ACTIVE'
               ORDER BY a.allocated_at DESC LIMIT 1) AS current_room
       FROM students s
       INNER JOIN departments d ON d.id = s.department_id
       ${whereClause}
       ORDER BY s.created_at DESC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );

    return { items, total, page, limit };
  }

  async findAssignedToProctor(
    proctorId: string,
    query: { search?: string; page?: number; limit?: number },
  ) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(100, Math.max(1, query.limit ?? 20));
    const offset = (page - 1) * limit;

    const params: unknown[] = [proctorId];
    let searchClause = '';

    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      const n = params.length;
      searchClause =
        `AND (s.student_id ILIKE $${n} OR s.full_name ILIKE $${n})`;
    }

    const scope = `
      FROM students s
      INNER JOIN departments d ON d.id = s.department_id
      INNER JOIN allocations a
        ON a.student_id = s.id AND a.status = 'ACTIVE'
      INNER JOIN beds bd ON bd.id = a.bed_id
      INNER JOIN rooms r ON r.id = bd.room_id
      INNER JOIN floors f ON f.id = r.floor_id
      INNER JOIN buildings b ON b.id = f.building_id
      WHERE EXISTS (
        SELECT 1
        FROM proctor_building_assignments pba
        WHERE pba.proctor_id = $1::uuid
          AND pba.building_id = b.id
          AND pba.is_active = TRUE
      )
      ${searchClause}
    `;

    const countRows = await runSql(
      `SELECT COUNT(DISTINCT s.id)::int AS total ${scope}`,
      params,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);

    const dataParams = [...params, limit, offset];
    const items = await runSql(
      `SELECT DISTINCT ON (s.id)
         s.id,
         s.student_id,
         s.full_name,
         d.name AS department,
         s.year_of_study,
         s.gender,
         r.room_number,
         b.name AS building_name,
         a.allocated_at
       ${scope}
       ORDER BY s.id, a.allocated_at DESC
       LIMIT $${dataParams.length - 1}
       OFFSET $${dataParams.length}`,
      dataParams,
    );

    return { items, total, page, limit };
  }

  async findOne(id: string) {
    const rows = await runSql(
      `SELECT s.id, s.student_id, s.full_name, s.phone, s.department_id,
              d.name AS department, s.academic_year_id,
              s.year_of_study, s.gender, s.photo_url, s.qr_code_token, s.status,
              s.created_at,
              (SELECT r.room_number FROM allocations a
                 INNER JOIN beds bd ON bd.id = a.bed_id
                 INNER JOIN rooms r ON r.id = bd.room_id
               WHERE a.student_id = s.id AND a.status = 'ACTIVE'
               ORDER BY a.allocated_at DESC LIMIT 1) AS current_room
       FROM students s
       INNER JOIN departments d ON d.id = s.department_id
       WHERE s.id = $1
       LIMIT 1`,
      [id],
    );
    if (!rows[0]) throw new NotFoundException('Student not found');
    return rows[0];
  }

  async update(id: string, dto: UpdateStudentDto) {
    const existing = await runSql(
      `SELECT id, student_id FROM students WHERE id = $1 LIMIT 1`,
      [id],
    );
    if (!existing[0]) throw new NotFoundException('Student not found');

    const sets: string[] = [];
    const params: unknown[] = [];
    const push = (col: string, val: unknown) => {
      if (val === undefined) return;
      params.push(val);
      sets.push(`${col} = $${params.length}`);
    };

    if (dto.studentId !== undefined) {
      const newCode = dto.studentId.trim();
      if (!newCode) throw new BadRequestException('studentId cannot be empty');
      const clash = await runSql(
        `SELECT id FROM students WHERE UPPER(student_id) = UPPER($1) AND id <> $2 LIMIT 1`,
        [newCode, id],
      );
      if (clash[0]) {
        throw new ConflictException(`Student ${newCode} already exists`);
      }
      push('student_id', newCode);
    }
    push('full_name', dto.fullName?.trim());
    push('phone', dto.phone);
    push('year_of_study', dto.yearOfStudy);
    push('gender', dto.gender);
    push('photo_url', dto.photoUrl);
    push('status', dto.status?.trim());
    push('academic_year_id', dto.academicYearId);

    let departmentId = dto.departmentId;
    if (!departmentId && dto.department?.trim()) {
      const dep = await runSql(
        `SELECT id FROM departments
         WHERE UPPER(code) = UPPER($1) OR LOWER(name) = LOWER($1) LIMIT 1`,
        [dto.department.trim()],
      );
      if (!dep[0]) {
        throw new BadRequestException(`Department '${dto.department}' not found`);
      }
      departmentId = String(dep[0]['id']);
    }
    push('department_id', departmentId);

    if (sets.length === 0) {
      throw new BadRequestException('No fields to update');
    }
    params.push(id);
    await runSql(
      `UPDATE students SET ${sets.join(', ')} WHERE id = $${params.length}`,
      params,
    );
    return this.findOne(id);
  }

  async remove(id: string) {
    const existing = await runSql(
      `SELECT id, student_id FROM students WHERE id = $1 LIMIT 1`,
      [id],
    );
    if (!existing[0]) throw new NotFoundException('Student not found');

    const active = await runSql(
      `SELECT id FROM allocations WHERE student_id = $1 AND status = 'ACTIVE' LIMIT 1`,
      [id],
    );
    if (active[0]) {
      throw new ConflictException(
        'Cannot delete a student with an active allocation; cancel or release it first',
      );
    }
    const history = await runSql(
      `SELECT COUNT(*)::int AS c FROM allocations WHERE student_id = $1`,
      [id],
    );
    if (Number(history[0]?.['c'] ?? 0) > 0) {
      // Preserve allocation history: archive instead of hard delete.
      await runSql(`UPDATE students SET status = 'Inactive' WHERE id = $1`, [id]);
      return { id, deleted: false, archived: true };
    }

    // Likes for other tables (leave/complaint/attendance) cascade or block.
    const dependent = await runSql(
      `SELECT
         (SELECT COUNT(*)::int FROM leaves WHERE student_id = $1) AS leaves,
         (SELECT COUNT(*)::int FROM complaints WHERE student_id = $1) AS complaints,
         (SELECT COUNT(*)::int FROM attendance_records WHERE student_id = $1) AS attendance`,
      [id],
    );
    const d = dependent[0] ?? {};
    if (
      Number(d['leaves'] ?? 0) > 0 ||
      Number(d['complaints'] ?? 0) > 0 ||
      Number(d['attendance'] ?? 0) > 0
    ) {
      await runSql(`UPDATE students SET status = 'Inactive' WHERE id = $1`, [id]);
      return { id, deleted: false, archived: true };
    }
    await runSql(`DELETE FROM students WHERE id = $1`, [id]);
    return { id, deleted: true, archived: false };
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
