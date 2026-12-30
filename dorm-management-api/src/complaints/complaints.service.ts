import {
  Inject,
  Injectable,
  NotFoundException,
  ForbiddenException,
} from '@nestjs/common';
import { resolveStudentId as resolveStudentEntity } from '../common/student.util.js';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateComplaintDto } from './dto/create-complaint.dto.js';
import { ResolveComplaintDto } from './dto/resolve-complaint.dto.js';
import {
  AssignComplaintDto,
  ComplaintFeedbackDto,
  ComplaintProgressDto,
} from './dto/complaint-workflow.dto.js';

@Injectable()
export class ComplaintsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async create(dto: CreateComplaintDto, actor?: { userId?: string; role?: string }) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;
    let rawStudentId = String(raw['studentId'] ?? raw['student_id'] ?? '');
    // A student creating a complaint defaults to their own profile (never trust
    // a client-supplied id for a STUDENT).
    if ((!rawStudentId) && actor?.role === 'STUDENT' && actor.userId) {
      const own = await runSql(
        `SELECT id FROM students WHERE user_id = $1::uuid LIMIT 1`,
        [actor.userId],
      );
      if (own[0]) rawStudentId = String(own[0]['id']);
    }
    if (actor?.role === 'STUDENT' && actor.userId && rawStudentId) {
      const own = await runSql(
        `SELECT id FROM students WHERE user_id = $1::uuid AND id::text = $2 LIMIT 1`,
        [actor.userId, rawStudentId],
      );
      const ownByCode = await runSql(
        `SELECT id FROM students WHERE user_id = $1::uuid AND student_id = $2 LIMIT 1`,
        [actor.userId, rawStudentId],
      );
      if (!own[0] && !ownByCode[0]) {
        throw new ForbiddenException(
          'Students can only submit complaints for their own profile',
        );
      }
      rawStudentId = own[0] ? String(own[0]['id']) : String(ownByCode[0]['id']);
    }
    const studentId = await this.resolveStudentId(rawStudentId);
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
              c.assigned_to, c.assigned_at, c.progress_notes,
              c.feedback, c.feedback_rating, c.updated_at,
              s.student_id AS student_code, s.full_name,
              u.email AS assigned_to_email
       FROM complaints c
       LEFT JOIN students s ON s.id = c.student_id
       LEFT JOIN users u ON u.id = c.assigned_to
       ${whereClause}
       ORDER BY c.created_at DESC`,
      params,
    );
  }

  async findOne(id: string) {
    const rows = await runSql(
      `SELECT c.*, s.student_id AS student_code, s.full_name,
              u.email AS assigned_to_email
       FROM complaints c
       LEFT JOIN students s ON s.id = c.student_id
       LEFT JOIN users u ON u.id = c.assigned_to
       WHERE c.id = $1`,
      [id],
    );
    if (!rows[0]) throw new NotFoundException('Complaint not found');
    return rows[0];
  }

  async assign(id: string, dto: AssignComplaintDto, actorUserId: string) {
    const comp = await this.findOne(id);
    if (dto.assignedTo) {
      const user = await runSql(`SELECT id FROM users WHERE id = $1 LIMIT 1`, [dto.assignedTo]);
      if (!user[0]) throw new NotFoundException('Assigned user not found');
    }
    const rows = await runSql(
      `UPDATE complaints
       SET assigned_to = $2, assigned_at = NOW(),
           status = CASE WHEN status = 'OPEN' THEN 'ASSIGNED' ELSE status END,
           progress_notes = COALESCE($3, progress_notes), updated_at = NOW()
       WHERE id = $1
       RETURNING id, assigned_to, assigned_at, status, progress_notes, updated_at`,
      [id, dto.assignedTo ?? null, dto.notes ?? null],
    );
    // Notify the assigned user.
    if (dto.assignedTo && dto.assignedTo !== actorUserId) {
      await runSql(
        `INSERT INTO notifications (user_id, title, message)
         VALUES ($1::uuid, 'Complaint assigned', $2)`,
        [dto.assignedTo, `Complaint "${comp['subject'] ?? 'Complaint'}" assigned to you`],
      );
    }
    return { ...(rows[0] as Record<string, unknown>), complaint_ref: comp['id'] };
  }

  async updateProgress(id: string, dto: ComplaintProgressDto) {
    await this.findOne(id);
    const status = String(dto.status ?? '').toUpperCase();
    const rows = await runSql(
      `UPDATE complaints
       SET status = $2::text,
           progress_notes = COALESCE($3::text, progress_notes),
           resolved_at = CASE WHEN $2::text IN ('RESOLVED','CLOSED')
                              THEN COALESCE(resolved_at, NOW())
                              ELSE resolved_at END,
           updated_at = NOW()
       WHERE id = $1::uuid
       RETURNING id, status, progress_notes, resolved_at, updated_at`,
      [id, status, dto.progressNotes ?? null],
    );
    return rows[0];
  }

  async addFeedback(id: string, dto: ComplaintFeedbackDto, actorStudentId?: string | null) {
    const comp = await this.findOne(id);
    if (actorStudentId && String(comp['student_id']) !== String(actorStudentId)) {
      throw new ForbiddenException('You can only give feedback on your own complaint');
    }
    const rows = await runSql(
      `UPDATE complaints
       SET feedback = $2, feedback_rating = COALESCE($3, feedback_rating), updated_at = NOW()
       WHERE id = $1
       RETURNING id, status, feedback, feedback_rating, updated_at`,
      [id, dto.feedback.trim(), dto.rating ?? null],
    );
    return rows[0];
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
