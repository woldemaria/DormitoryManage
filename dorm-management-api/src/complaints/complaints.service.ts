import { Inject, Injectable, NotFoundException } from '@nestjs/common';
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
    const studentId = (raw['studentId'] ?? raw['student_id'] ?? null) as string | null;
    const category = String(raw['category'] ?? 'GENERAL');
    const subject = String(raw['subject'] ?? raw['title'] ?? '');
    const description = String(raw['description'] ?? '');

    const rows = await runSql(
      `INSERT INTO complaints (student_id, category, subject, description, status)
       VALUES ($1, $2, $3, $4, 'OPEN')
       RETURNING id, student_id, category, subject, description, status, created_at`,
      [studentId, category, subject, description],
    );
    return rows[0];
  }

  async list(role?: string) {
    void role;
    return runSql(
      `SELECT c.id, c.student_id, c.category, c.subject, c.description,
              c.status, c.resolution_notes, c.created_at, c.resolved_at,
              s.student_id, s.full_name
       FROM complaints c
       LEFT JOIN students s ON s.id = c.student_id
       ORDER BY c.created_at DESC`,
    );
  }

  async resolve(id: string, dto: ResolveComplaintDto) {
    const raw = dto as unknown as Record<string, unknown>;
    const notes = (raw['resolutionNotes'] ?? raw['resolution_notes'] ?? raw['notes'] ?? null) as string | null;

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
