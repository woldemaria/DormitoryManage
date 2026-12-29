import {
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateDepartmentDto } from './dto/create-department.dto.js';

@Injectable()
export class DepartmentsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async create(dto: CreateDepartmentDto) {
    void this.db;
    const code = dto.code.trim().toUpperCase();
    const name = dto.name.trim();

    const existing = await runSql(
      `SELECT id FROM departments WHERE UPPER(code) = $1 LIMIT 1`,
      [code],
    );
    if (existing[0]) {
      throw new ConflictException(`Department code '${code}' already exists`);
    }

    const rows = await runSql(
      `INSERT INTO departments (code, name)
       VALUES ($1, $2)
       RETURNING id, code, name`,
      [code, name],
    );
    return rows[0];
  }

  async findAll() {
    return runSql(
      `SELECT d.id, d.code, d.name,
              COUNT(s.id)::int AS student_count
       FROM departments d
       LEFT JOIN students s ON s.department_id = d.id
       GROUP BY d.id, d.code, d.name
       ORDER BY d.code ASC`,
    );
  }

  async findOne(id: string) {
    const rows = await runSql(
      `SELECT d.id, d.code, d.name,
              COUNT(s.id)::int AS student_count
       FROM departments d
       LEFT JOIN students s ON s.department_id = d.id
       WHERE d.id = $1
       GROUP BY d.id, d.code, d.name
       LIMIT 1`,
      [id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Department not found');
    }
    return rows[0];
  }

  async remove(id: string) {
    const rows = await runSql(
      `DELETE FROM departments WHERE id = $1 RETURNING id, code, name`,
      [id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Department not found');
    }
    return { deleted: true, department: rows[0] };
  }
}
