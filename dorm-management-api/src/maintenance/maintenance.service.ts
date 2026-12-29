import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateMaintenanceDto } from './dto/create-maintenance.dto.js';
import { AssignMaintenanceDto } from './dto/assign-maintenance.dto.js';

@Injectable()
export class MaintenanceService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async create(dto: CreateMaintenanceDto) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;
    const roomId = (raw['roomId'] ?? raw['room_id'] ?? null) as string | null;
    const reportedBy = (raw['reportedBy'] ?? raw['reported_by'] ?? raw['studentId'] ?? null) as string | null;
    const category = String(raw['category'] ?? 'GENERAL');
    const priority = String(raw['priority'] ?? 'MEDIUM');
    const description = String(raw['description'] ?? '');

    const rows = await runSql(
      `INSERT INTO maintenance_requests (room_id, reported_by, category, priority, description, status)
       VALUES ($1, $2, $3, $4, $5, 'OPEN')
       RETURNING id, room_id, reported_by, category, priority, description, status, created_at`,
      [roomId, reportedBy, category, priority, description],
    );
    return rows[0];
  }

  async list(category?: string, status?: string) {
    const conditions: string[] = [];
    const params: unknown[] = [];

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
              r.room_number, b.code AS building_code
       FROM maintenance_requests m
       LEFT JOIN rooms r ON r.id = m.room_id
       LEFT JOIN floors f ON f.id = r.floor_id
       LEFT JOIN buildings b ON b.id = f.building_id
       ${whereClause}
       ORDER BY m.created_at DESC`,
      params,
    );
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
