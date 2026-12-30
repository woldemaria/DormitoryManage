import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { resolveStudentId as resolveStudentEntity } from '../common/student.util.js';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateComplaintDto } from './dto/create-complaint.dto.js';
import { ResolveComplaintDto } from './dto/resolve-complaint.dto.js';

@Injectable()
export class ComplaintsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async create(dto: CreateComplaintDto) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;
    const studentId = await this.resolveStudentId(
      String(raw['studentId'] ?? raw['student_id'] ?? ''),
    );
    const category = String(raw['category'] ?? 'GENERAL');
    const subject = String(
      raw['subject'] ?? raw['title'] ?? category ?? 'Complaint',
    );
    const description = String(raw['description'] ?? '');

    const rows = await runSql(
      `INSERT INTO complaints (student_id, category, subject, description, status)
       VALUES ($1, $2, $3, $4, 'OPEN')
       RETURNING id, student_id, category, subject, description, status, created_at`,
      [studentId, category, subject, description],
    );
    return rows[0];
  }

  private async resolveStudentId(rawStudentId: string): Promise<string> {
    return resolveStudentEntity(rawStudentId);
  }

  async list(userId?: string, role?: string) {
    const isStudent = role === 'STUDENT';
    if (isStudent && !userId) {
      return [];
    }
    const params: unknown[] = [];
    let whereClause = '';
    if (isStudent) {
      if (!userId) return [];
      params.push(userId);
      whereClause = 'WHERE s.user_id = $1';
    } else if (role === 'PROCTOR') {
      if (!userId) return [];
      params.push(userId);
      whereClause = `WHERE EXISTS (
        SELECT 1
        FROM allocations a
        INNER JOIN beds bd ON bd.id = a.bed_id
        INNER JOIN rooms r ON r.id = bd.room_id
        INNER JOIN floors f ON f.id = r.floor_id
        INNER JOIN proctor_building_assignments pba
          ON pba.building_id = f.building_id
         AND pba.proctor_id = $1::uuid
         AND pba.is_active = TRUE
        WHERE a.student_id = s.id
          AND a.status = 'ACTIVE'
      )`;
    }

    return runSql(
      `SELECT c.id, c.student_id, c.category, c.subject, c.description,
              c.status, c.resolution_notes, c.created_at, c.resolved_at,
              s.student_id, s.full_name
       FROM complaints c
       LEFT JOIN students s ON s.id = c.student_id
       ${whereClause}
       ORDER BY c.created_at DESC`,
      params,
    );
  }

  async resolve(id: string, dto: ResolveComplaintDto) {
    const raw = dto as unknown as Record<string, unknown>;
    const notes = (raw['resolutionNotes'] ?? raw['resolution_notes'] ??
      raw['resolution'] ?? raw['notes'] ?? null) as string | null;

    const rows = await runSql(
      `UPDATE complaints
       SET status = 'RESOLVED',
           resolution_notes = COALESCE($1, resolution_notes),
           resolved_at = NOW()
       WHERE id = $2
       RETURNING id, student_id, category, subject, status, resolution_notes, resolved_at`,
      [notes, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Complaint not found');
    }
    return rows[0];
  }
}
