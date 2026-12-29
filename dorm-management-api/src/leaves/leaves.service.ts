import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateLeaveDto } from './dto/create-leave.dto.js';
import { ReviewLeaveDto } from './dto/review-leave.dto.js';

@Injectable()
export class LeavesService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async apply(dto: CreateLeaveDto) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;
    const studentId = String(raw['studentId'] ?? raw['student_id'] ?? '');
    const leaveType = String(raw['leaveType'] ?? raw['leave_type'] ?? 'PERSONAL');
    const startDate = String(raw['startDate'] ?? raw['start_date'] ?? '');
    const endDate = String(raw['endDate'] ?? raw['end_date'] ?? '');
    const reason = (raw['reason'] ?? null) as string | null;

    const rows = await runSql(
      `INSERT INTO leaves (student_id, leave_type, start_date, end_date, reason, status)
       VALUES ($1, $2, $3::date, $4::date, $5, 'PENDING')
       RETURNING id, student_id, leave_type, start_date, end_date, reason, status, created_at`,
      [studentId, leaveType, startDate, endDate, reason],
    );
    return rows[0];
  }

  async review(id: string, reviewerId: string, dto: ReviewLeaveDto) {
    const raw = dto as unknown as Record<string, unknown>;
    const status = String(raw['status'] ?? 'APPROVED').toUpperCase();
    const reviewNotes = (raw['reviewNotes'] ?? raw['review_notes'] ?? raw['notes'] ?? null) as string | null;

    const rows = await runSql(
      `UPDATE leaves
       SET status = $1,
           reviewed_by = $2,
           review_notes = COALESCE($3, review_notes),
           reviewed_at = NOW()
       WHERE id = $4
       RETURNING id, student_id, leave_type, start_date, end_date, status, reviewed_by, review_notes, reviewed_at`,
      [status, reviewerId, reviewNotes, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Leave request not found');
    }
    return rows[0];
  }

  async markReturned(id: string) {
    const rows = await runSql(
      `UPDATE leaves
       SET status = 'RETURNED',
           returned_at = NOW()
       WHERE id = $1
       RETURNING id, student_id, leave_type, start_date, end_date, status, returned_at`,
      [id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Leave request not found');
    }
    return rows[0];
  }

  async overdueReturns() {
    return runSql(
      `SELECT l.id, l.student_id, l.leave_type, l.start_date, l.end_date, l.status,
              s.student_id, s.full_name,
              (CURRENT_DATE - l.end_date)::int AS days_overdue
       FROM leaves l
       LEFT JOIN students s ON s.id = l.student_id
       WHERE l.status = 'APPROVED'
         AND l.end_date < CURRENT_DATE
       ORDER BY l.end_date ASC`,
    );
  }
}
