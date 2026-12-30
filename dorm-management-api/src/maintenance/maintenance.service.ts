import {
  BadRequestException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { resolveStudentId as resolveStudentEntity } from '../common/student.util.js';
import { CreateMaintenanceDto } from './dto/create-maintenance.dto.js';
import { AssignMaintenanceDto } from './dto/assign-maintenance.dto.js';

@Injectable()
export class MaintenanceService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async create(dto: CreateMaintenanceDto, reporterUserId?: string) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;

    let roomId = (raw['roomId'] ?? raw['room_id'] ?? null) as string | null;
    if (!roomId && raw['roomNumber']) {
      const rooms = await runSql(
        `SELECT id FROM rooms WHERE room_number = $1 ORDER BY id LIMIT 1`,
        [String(raw['roomNumber']).trim()],
      );
      if (!rooms[0]) {
        throw new BadRequestException(
          `Room '${raw['roomNumber']}' was not found`,
        );
      }
      roomId = String(rooms[0]['id']);
    }
    if (!roomId) {
      throw new BadRequestException('roomId or roomNumber is required');
    }

    let reportedBy: string | null = reporterUserId ?? null;
    const rawReportedBy = raw['studentId'] ?? raw['student_id'] ?? raw['reportedBy'] ?? null;
    if (rawReportedBy) {
      const studentId = await resolveStudentEntity(rawReportedBy);
      const owners = await runSql(
        `SELECT user_id FROM students WHERE id = $1 LIMIT 1`,
        [studentId],
      );
      reportedBy = owners[0]?.['user_id']
        ? String(owners[0]['user_id'])
        : reportedBy;
    }

    const category = String(raw['category'] ?? 'GENERAL');
    const priority = String(raw['priority'] ?? 'MEDIUM');
    const description = String(
      raw['description'] ?? raw['issue'] ?? raw['message'] ??
        'Maintenance request',
    );

    const rows = await runSql(
      `INSERT INTO maintenance_requests (room_id, reported_by, category, priority, description, status)
       VALUES ($1, $2, $3, $4, $5, 'OPEN')
       RETURNING id, room_id, reported_by, category, priority, description, status, created_at`,
      [roomId, reportedBy, category, priority, description],
    );
    return rows[0];
  }

  async list(category?: string, status?: string, userId?: string, role?: string) {
    const conditions: string[] = [];
    const params: unknown[] = [];

    if (role === 'STUDENT') {
      if (!userId) return [];
      params.push(userId);
      conditions.push(`(m.reported_by = $${params.length} OR s.user_id = $${params.length})`);
    } else if (role === 'PROCTOR') {
      if (!userId) return [];
      params.push(userId);
      conditions.push(`EXISTS (
        SELECT 1
        FROM proctor_building_assignments pba
        WHERE pba.proctor_id = $${params.length}::uuid
          AND pba.building_id = f.building_id
          AND pba.is_active = TRUE
      )`);
    }
    if (category) {
      params.push(category);
      conditions.push(`m.category = $${params.length}`);
    }
    if (status) {
      params.push(status);
      conditions.push(`m.status = $${params.length}`);
    }

    const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

    return runSql(
      `SELECT m.id, m.room_id, m.reported_by, m.assigned_to, m.category,
              m.priority, m.description, m.status, m.created_at, m.completed_at,
              r.room_number, b.code AS building_code,
              s.student_id, s.full_name
       FROM maintenance_requests m
       LEFT JOIN rooms r ON r.id = m.room_id
       LEFT JOIN floors f ON f.id = r.floor_id
       LEFT JOIN buildings b ON b.id = f.building_id
       LEFT JOIN students s ON s.id = m.reported_by OR s.user_id = m.reported_by
       ${whereClause}
       ORDER BY m.created_at DESC`,
      params,
    );
  }

  async updateStatus(id: string, status: string) {
    const normalized = String(status ?? '').toUpperCase();
    const allowed = ['OPEN', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'RESOLVED', 'CLOSED'];
    if (!allowed.includes(normalized)) {
      throw new BadRequestException(
        `Invalid status '${status}'. Allowed: ${allowed.join(', ')}`,
      );
    }

    const rows = await runSql(
      `UPDATE maintenance_requests
       SET status = $1::varchar,
           completed_at = CASE WHEN $1::varchar = 'COMPLETED'
                              THEN COALESCE(completed_at, NOW()) ELSE completed_at END
       WHERE id = $2
       RETURNING id, room_id, reported_by, assigned_to, category, priority, status, created_at, completed_at`,
      [normalized, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Maintenance request not found');
    }
    return rows[0];
  }

  async assign(id: string, dto: AssignMaintenanceDto) {
    const raw = dto as unknown as Record<string, unknown>;
    const assigneeId = String(raw['assignedTo'] ?? raw['assigned_to'] ?? raw['staffId'] ?? '');

    const rows = await runSql(
      `UPDATE maintenance_requests
       SET assigned_to = $1,
           status = CASE WHEN status = 'OPEN' THEN 'IN_PROGRESS' ELSE status END
       WHERE id = $2
       RETURNING id, room_id, assigned_to, category, priority, status`,
      [assigneeId, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Maintenance request not found');
    }
    return rows[0];
  }

  async complete(id: string) {
    const rows = await runSql(
      `UPDATE maintenance_requests
       SET status = 'COMPLETED',
           completed_at = NOW()
       WHERE id = $1
       RETURNING id, room_id, assigned_to, category, priority, status, completed_at`,
      [id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Maintenance request not found');
    }
    return rows[0];
  }
}
