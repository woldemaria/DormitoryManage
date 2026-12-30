import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql, runInTx } from '../prisma/db-queries.js';
import {
  CreateMaintenanceRequestDto,
  UpdateMaintenanceRequestDto,
} from '../dormitory/dto/accommodation.dto.js';

const STATUSES = [
  'REPORTED',
  'PENDING',
  'ASSIGNED',
  'IN_PROGRESS',
  'COMPLETED',
  'REJECTED',
];
const PRIORITIES = ['LOW', 'MEDIUM', 'HIGH', 'URGENT'];
const CATEGORIES = [
  'GENERAL',
  'PLUMBING',
  'ELECTRICAL',
  'FURNITURE',
  'DOOR',
  'WINDOW',
  'BED',
  'CLEANING',
  'OTHER',
];

export interface Actor {
  userId: string;
  role: string;
}

@Injectable()
export class MaintenanceWorkflowService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  private isGlobalAdmin(role: string): boolean {
    return role === 'ADMIN' || role === 'DIRECTOR';
  }

  private assertManage(actor: Actor): void {
    if (!['ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR'].includes(actor.role)) {
      throw new ForbiddenException('You cannot manage maintenance requests');
    }
  }

  private async scopedBuildingIds(actor: Actor): Promise<string[] | null> {
    if (this.isGlobalAdmin(actor.role)) return null;
    if (actor.role === 'SUPERVISOR') {
      const rows = await runSql(
        `SELECT building_id FROM supervisor_building_assignments
         WHERE supervisor_id = $1::uuid AND is_active = TRUE`,
        [actor.userId],
      );
      return rows.map((r) => String(r['building_id']));
    }
    if (actor.role === 'PROCTOR') {
      const rows = await runSql(
        `SELECT building_id FROM proctor_building_assignments
         WHERE proctor_id = $1::uuid AND is_active = TRUE`,
        [actor.userId],
      );
      return rows.map((r) => String(r['building_id']));
    }
    return [];
  }

  // -------------------------------------------------------------------------
  // Create
  // -------------------------------------------------------------------------

  async create(dto: CreateMaintenanceRequestDto, actor: Actor) {
    // Resolve the location hierarchy (building/floor follow the room or bed).
    let buildingId = dto.buildingId ?? null;
    let floorId = dto.floorId ?? null;
    let roomId = dto.roomId ?? null;
    let bedId = dto.bedId ?? null;

    // Legacy client compatibility: resolve roomNumber -> roomId when needed.
    const raw = dto as unknown as Record<string, unknown>;
    if (!roomId && !bedId && !floorId && !buildingId && raw['roomNumber']) {
      const byNumber = await runSql(
        `SELECT id FROM rooms WHERE room_number = $1 ORDER BY id LIMIT 1`,
        [String(raw['roomNumber']).trim()],
      );
      if (byNumber[0]) roomId = String(byNumber[0]['id']);
    }

    if (bedId) {
      const bed = await runSql(
        `SELECT bd.id, bd.room_id, r.floor_id, f.building_id
         FROM beds bd INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id WHERE bd.id = $1`,
        [bedId],
      );
      if (!bed[0]) throw new NotFoundException('Bed not found');
      roomId = String(bed[0]['room_id']);
      floorId = String(bed[0]['floor_id']);
      buildingId = String(bed[0]['building_id']);
    } else if (roomId) {
      const room = await runSql(
        `SELECT r.id, r.floor_id, f.building_id FROM rooms r
         INNER JOIN floors f ON f.id = r.floor_id WHERE r.id = $1`,
        [roomId],
      );
      if (!room[0]) throw new NotFoundException('Room not found');
      floorId = String(room[0]['floor_id']);
      buildingId = String(room[0]['building_id']);
    } else if (floorId) {
      const floor = await runSql(
        `SELECT building_id FROM floors WHERE id = $1`,
        [floorId],
      );
      if (!floor[0]) throw new NotFoundException('Floor not found');
      buildingId = String(floor[0]['building_id']);
    }
    if (dto.assetId) {
      const asset = await runSql(
        `SELECT id, building_id, floor_id, room_id FROM furniture_assets WHERE id = $1`,
        [dto.assetId],
      );
      if (!asset[0]) throw new NotFoundException('Asset not found');
      buildingId =
        buildingId ??
        (asset[0]['building_id'] ? String(asset[0]['building_id']) : null);
      floorId =
        floorId ?? (asset[0]['floor_id'] ? String(asset[0]['floor_id']) : null);
      roomId =
        roomId ?? (asset[0]['room_id'] ? String(asset[0]['room_id']) : null);
    }

    if (!buildingId && !roomId && !bedId && !dto.assetId) {
      throw new BadRequestException(
        'At least one of buildingId, floorId, roomId, bedId or assetId is required',
      );
    }

    if (
      buildingId &&
      !this.isGlobalAdmin(actor.role) &&
      actor.role !== 'STUDENT'
    ) {
      const scope = await this.scopedBuildingIds(actor);
      if (scope !== null && !scope.includes(buildingId)) {
        throw new ForbiddenException('You are not assigned to this building');
      }
    }

    const priority = (dto.priority ?? 'MEDIUM').toUpperCase();
    if (!PRIORITIES.includes(priority))
      throw new BadRequestException('Invalid priority');
    const category = (dto.category ?? 'GENERAL').toUpperCase();
    if (!CATEGORIES.includes(category)) {
      throw new BadRequestException(`Invalid category '${category}'`);
    }

    return runInTx(async (tx) => {
      const rows = await tx(
        `INSERT INTO maintenance_requests
           (building_id, floor_id, room_id, bed_id, asset_id, reported_by,
            title, category, priority, description, status, before_image_url)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,'REPORTED',$11)
         RETURNING id, building_id, floor_id, room_id, bed_id, asset_id,
                   reported_by, title, category, priority, description,
                   status, created_at`,
        [
          buildingId,
          floorId,
          roomId,
          bedId,
          dto.assetId ?? null,
          actor.userId,
          dto.title?.trim() || 'Maintenance request',
          category,
          priority,
          dto.description.trim(),
          dto.beforeImageUrl ?? null,
        ],
      );
      const id = String(rows[0]['id']);
      // Mark the asset as under maintenance when a furniture asset is reported.
      if (dto.assetId) {
        await tx(
          `UPDATE furniture_assets
           SET condition = 'UNDER_MAINTENANCE', updated_at = NOW()
           WHERE id = $1 AND condition NOT IN ('UNUSABLE')`,
          [dto.assetId],
        );
        await tx(
          `INSERT INTO asset_history (asset_id, action, new_condition, notes, performed_by)
           VALUES ($1, 'MAINTENANCE_REQUESTED', 'UNDER_MAINTENANCE', $2, $3)`,
          [dto.assetId, `Maintenance request ${id}`, actor.userId],
        );
      }
      // If the reported bed is available, flag it for maintenance.
      if (bedId) {
        await tx(
          `UPDATE beds
           SET status = CASE WHEN status = 'AVAILABLE' THEN 'MAINTENANCE' ELSE status END,
               maintenance_status = 'PENDING', updated_at = NOW()
           WHERE id = $1`,
          [bedId],
        );
      }
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'MAINTENANCE_CREATE', 'maintenance_requests', $2, $3::jsonb)`,
        [
          actor.userId,
          id,
          JSON.stringify(dto as unknown as Record<string, unknown>),
        ],
      );
      return rows[0];
    });
  }

  // -------------------------------------------------------------------------
  // List
  // -------------------------------------------------------------------------

  async list(
    actor: Actor,
    query: {
      status?: string;
      priority?: string;
      category?: string;
      buildingId?: string;
      roomId?: string;
      assetId?: string;
      search?: string;
      page?: number;
      limit?: number;
    },
  ) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(200, Math.max(1, query.limit ?? 25));
    const offset = (page - 1) * limit;
    const params: unknown[] = [];
    const where: string[] = [];
    const scope = await this.scopedBuildingIds(actor);
    if (actor.role === 'STUDENT') {
      params.push(actor.userId);
      where.push(`m.reported_by = $${params.length}::uuid`);
    } else if (scope !== null) {
      if (scope.length === 0)
        return { items: [], total: 0, page, limit, totalPages: 0 };
      params.push(scope);
      where.push(`m.building_id = ANY($${params.length}::uuid[])`);
    }
    if (query.status) {
      params.push(query.status.toUpperCase());
      where.push(`m.status = $${params.length}`);
    }
    if (query.priority) {
      params.push(query.priority.toUpperCase());
      where.push(`m.priority = $${params.length}`);
    }
    if (query.category) {
      params.push(query.category.toUpperCase());
      where.push(`m.category = $${params.length}`);
    }
    if (query.buildingId) {
      params.push(query.buildingId);
      where.push(`m.building_id = $${params.length}::uuid`);
    }
    if (query.roomId) {
      params.push(query.roomId);
      where.push(`m.room_id = $${params.length}::uuid`);
    }
    if (query.assetId) {
      params.push(query.assetId);
      where.push(`m.asset_id = $${params.length}::uuid`);
    }
    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      where.push(
        `(COALESCE(m.title,'') ILIKE $${params.length} OR COALESCE(m.description,'') ILIKE $${params.length} OR COALESCE(m.technician_name,'') ILIKE $${params.length})`,
      );
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const base = `
      FROM maintenance_requests m
      LEFT JOIN buildings b ON b.id = m.building_id
      LEFT JOIN floors f ON f.id = m.floor_id
      LEFT JOIN rooms r ON r.id = m.room_id
      LEFT JOIN beds bd ON bd.id = m.bed_id
      LEFT JOIN furniture_assets a ON a.id = m.asset_id
      LEFT JOIN users u ON u.id = m.reported_by
    `;
    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total ${base} ${whereClause}`,
      params,
    );
    const dataParams = [...params, limit, offset];
    const rows = await runSql(
      `SELECT m.*, b.code AS building_code, b.name AS building_name,
              f.number AS floor_number, r.room_number, bd.bed_number,
              a.asset_name, a.asset_code, u.email AS reported_by_email
       ${base} ${whereClause}
       ORDER BY CASE m.priority WHEN 'URGENT' THEN 0 WHEN 'HIGH' THEN 1
                               WHEN 'MEDIUM' THEN 2 ELSE 3 END,
                m.created_at DESC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);
    return {
      items: rows.map((r) => this.mapRequest(r)),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  private mapRequest(r: Record<string, unknown>) {
    const title = r['title']
      ? String(r['title'])
      : String(r['description'] ?? 'Maintenance');
    return {
      id: String(r['id']),
      buildingId: r['building_id'] ? String(r['building_id']) : null,
      buildingCode: r['building_code'] ? String(r['building_code']) : null,
      buildingName: r['building_name'] ? String(r['building_name']) : null,
      floorId: r['floor_id'] ? String(r['floor_id']) : null,
      floorNumber: r['floor_number'] == null ? null : Number(r['floor_number']),
      roomId: r['room_id'] ? String(r['room_id']) : null,
      roomNumber: r['room_number'] ? String(r['room_number']) : null,
      bedId: r['bed_id'] ? String(r['bed_id']) : null,
      bedNumber: r['bed_number'] ? String(r['bed_number']) : null,
      assetId: r['asset_id'] ? String(r['asset_id']) : null,
      assetName: r['asset_name'] ? String(r['asset_name']) : null,
      assetCode: r['asset_code'] ? String(r['asset_code']) : null,
      title,
      category: String(r['category'] ?? 'GENERAL'),
      priority: String(r['priority'] ?? 'MEDIUM'),
      description: String(r['description'] ?? ''),
      status: String(r['status'] ?? 'REPORTED'),
      reportedBy: r['reported_by'] ? String(r['reported_by']) : null,
      reportedByEmail: r['reported_by_email']
        ? String(r['reported_by_email'])
        : null,
      assignedTo: r['assigned_to'] ? String(r['assigned_to']) : null,
      technicianName: r['technician_name']
        ? String(r['technician_name'])
        : null,
      estimatedCost:
        r['estimated_cost'] == null ? null : Number(r['estimated_cost']),
      actualCost: r['actual_cost'] == null ? null : Number(r['actual_cost']),
      repairDescription: r['repair_description']
        ? String(r['repair_description'])
        : null,
      maintenanceDate: r['maintenance_date']
        ? String(r['maintenance_date'])
        : null,
      beforeImageUrl: r['before_image_url']
        ? String(r['before_image_url'])
        : null,
      afterImageUrl: r['after_image_url'] ? String(r['after_image_url']) : null,
      rejectionReason: r['rejection_reason']
        ? String(r['rejection_reason'])
        : null,
      createdAt: r['created_at'] ? String(r['created_at']) : null,
      completedAt: r['completed_at'] ? String(r['completed_at']) : null,
      updatedAt: r['updated_at'] ? String(r['updated_at']) : null,
    };
  }

  async getDetails(id: string, actor: Actor) {
    const rows = await runSql(
      `SELECT m.*, b.code AS building_code, b.name AS building_name,
              f.number AS floor_number, r.room_number, bd.bed_number,
              a.asset_name, a.asset_code, u.email AS reported_by_email
       FROM maintenance_requests m
       LEFT JOIN buildings b ON b.id = m.building_id
       LEFT JOIN floors f ON f.id = m.floor_id
       LEFT JOIN rooms r ON r.id = m.room_id
       LEFT JOIN beds bd ON bd.id = m.bed_id
       LEFT JOIN furniture_assets a ON a.id = m.asset_id
       LEFT JOIN users u ON u.id = m.reported_by
       WHERE m.id = $1`,
      [id],
    );
    if (!rows[0]) throw new NotFoundException('Maintenance request not found');
    await this.assertRequestAccess(rows[0], actor);
    return this.mapRequest(rows[0]);
  }

  private async assertRequestAccess(
    row: Record<string, unknown>,
    actor: Actor,
  ): Promise<void> {
    if (this.isGlobalAdmin(actor.role)) return;
    if (actor.role === 'STUDENT') {
      if (String(row['reported_by'] ?? '') !== actor.userId) {
        throw new ForbiddenException('Access denied');
      }
      return;
    }
    const scope = await this.scopedBuildingIds(actor);
    if (
      scope !== null &&
      row['building_id'] &&
      !scope.includes(String(row['building_id']))
    ) {
      throw new ForbiddenException('You are not assigned to this building');
    }
  }

  // -------------------------------------------------------------------------
  // Update workflow (status, technician, costs, photos, completion)
  // -------------------------------------------------------------------------

  async update(id: string, dto: UpdateMaintenanceRequestDto, actor: Actor) {
    this.assertManage(actor);
    return runInTx(async (tx) => {
      const current = await tx(
        `SELECT * FROM maintenance_requests WHERE id = $1 FOR UPDATE`,
        [id],
      );
      if (!current[0])
        throw new NotFoundException('Maintenance request not found');
      const scope = await this.scopedBuildingIds(actor);
      if (
        scope !== null &&
        current[0]['building_id'] &&
        !scope.includes(String(current[0]['building_id']))
      ) {
        throw new ForbiddenException('You are not assigned to this building');
      }
      const currentStatus = String(current[0]['status']);

      const sets: string[] = [];
      const params: unknown[] = [];
      const push = (col: string, val: unknown) => {
        if (val === undefined) return;
        params.push(val);
        sets.push(`${col} = $${params.length}`);
      };

      if (dto.status !== undefined) {
        const next = dto.status.toUpperCase();
        if (!STATUSES.includes(next))
          throw new BadRequestException('Invalid status');
        if (currentStatus === 'COMPLETED' && next !== 'COMPLETED') {
          throw new ConflictException(
            'Completed maintenance requests cannot be reopened',
          );
        }
        push('status', next);
        if (next === 'COMPLETED') {
          push('completed_at', new Date());
        }
        if (next === 'REJECTED' && dto.rejectionReason) {
          push('rejection_reason', dto.rejectionReason);
        }
      }
      push('priority', dto.priority?.toUpperCase());
      push('technician_name', dto.technicianName);
      if (dto.assignedTo !== undefined)
        push('assigned_to', dto.assignedTo || null);
      push('estimated_cost', dto.estimatedCost);
      push('actual_cost', dto.actualCost);
      push('repair_description', dto.repairDescription);
      if (dto.maintenanceDate)
        push('maintenance_date', new Date(dto.maintenanceDate));
      push('before_image_url', dto.beforeImageUrl);
      push('after_image_url', dto.afterImageUrl);
      push('rejection_reason', dto.rejectionReason);

      if (sets.length === 0)
        throw new BadRequestException('No fields to update');
      sets.push('updated_at = NOW()');
      params.push(id);
      const updated = await tx(
        `UPDATE maintenance_requests SET ${sets.join(', ')} WHERE id = $${params.length}
         RETURNING id, status, assigned_to, technician_name, estimated_cost,
                   actual_cost, repair_description, maintenance_date,
                   before_image_url, after_image_url, completed_at`,
        params,
      );

      const nextStatus = dto.status ? dto.status.toUpperCase() : currentStatus;

      // Completion side-effects: restore asset/bed state.
      if (nextStatus === 'COMPLETED' && currentStatus !== 'COMPLETED') {
        if (current[0]['asset_id']) {
          await tx(
            `UPDATE furniture_assets
             SET condition = CASE WHEN condition = 'UNUSABLE' THEN 'UNUSABLE'
                                  WHEN condition = 'UNDER_MAINTENANCE' THEN 'GOOD'
                                  ELSE condition END,
                 updated_at = NOW()
             WHERE id = $1`,
            [current[0]['asset_id']],
          );
          await tx(
            `INSERT INTO asset_history (asset_id, action, new_condition, notes, performed_by)
             VALUES ($1, 'MAINTENANCE_COMPLETED', 'GOOD', $2, $3)`,
            [
              current[0]['asset_id'],
              dto.repairDescription ?? null,
              actor.userId,
            ],
          );
        }
        if (current[0]['bed_id']) {
          await tx(
            `UPDATE beds
             SET status = CASE WHEN status = 'MAINTENANCE' THEN 'AVAILABLE' ELSE status END,
                 maintenance_status = 'COMPLETED', updated_at = NOW()
             WHERE id = $1`,
            [current[0]['bed_id']],
          );
        }
      }
      if (nextStatus === 'REJECTED' && currentStatus !== 'REJECTED') {
        if (current[0]['bed_id']) {
          await tx(
            `UPDATE beds
             SET status = CASE WHEN status = 'MAINTENANCE' THEN 'AVAILABLE' ELSE status END,
                 maintenance_status = 'NONE', updated_at = NOW()
             WHERE id = $1`,
            [current[0]['bed_id']],
          );
        }
        if (current[0]['asset_id']) {
          await tx(
            `UPDATE furniture_assets
             SET condition = CASE WHEN condition = 'UNDER_MAINTENANCE' THEN 'GOOD' ELSE condition END,
                 updated_at = NOW()
             WHERE id = $1`,
            [current[0]['asset_id']],
          );
        }
      }
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'MAINTENANCE_UPDATE', 'maintenance_requests', $2, $3::jsonb)`,
        [
          actor.userId,
          id,
          JSON.stringify({
            before: { status: currentStatus },
            after: { status: nextStatus, ...dto },
          }),
        ],
      );
      return {
        id,
        updated: true,
        status: nextStatus,
        previousStatus: currentStatus,
      };
    });
  }

  /** Re-read a request through the shared camelCase mapper. */
  async reloadRequest(id: string): Promise<Record<string, unknown>> {
    const rows = await runSql(
      `SELECT m.*, b.code AS building_code, b.name AS building_name,
              f.number AS floor_number, r.room_number, bd.bed_number,
              a.asset_name, a.asset_code, u.email AS reported_by_email
       FROM maintenance_requests m
       LEFT JOIN buildings b ON b.id = m.building_id
       LEFT JOIN floors f ON f.id = m.floor_id
       LEFT JOIN rooms r ON r.id = m.room_id
       LEFT JOIN beds bd ON bd.id = m.bed_id
       LEFT JOIN furniture_assets a ON a.id = m.asset_id
       LEFT JOIN users u ON u.id = m.reported_by
       WHERE m.id = $1`,
      [id],
    );
    return rows[0] ? this.mapRequest(rows[0]) : {};
  }

  async assign(
    id: string,
    body: {
      technicianName?: string;
      assignedTo?: string;
      estimatedCost?: number;
    },
    actor: Actor,
  ) {
    this.assertManage(actor);
    return this.update(
      id,
      {
        technicianName: body.technicianName,
        assignedTo: body.assignedTo,
        estimatedCost: body.estimatedCost,
      },
      actor,
    );
  }

  async close(
    id: string,
    body: {
      repairDescription?: string;
      actualCost?: number;
      afterImageUrl?: string;
    },
    actor: Actor,
  ) {
    this.assertManage(actor);
    return this.update(
      id,
      {
        status: 'COMPLETED',
        repairDescription: body.repairDescription,
        actualCost: body.actualCost,
        afterImageUrl: body.afterImageUrl,
      },
      actor,
    );
  }

  async stats(actor: Actor, buildingId?: string) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    const where: string[] = [];
    if (buildingId) {
      params.push(buildingId);
      where.push(`m.building_id = $${params.length}::uuid`);
    } else if (scope !== null) {
      if (scope.length === 0) {
        return {
          total: 0,
          byStatus: {},
          byPriority: {},
          byCategory: {},
          totalActualCost: 0,
        };
      }
      params.push(scope);
      where.push(`m.building_id = ANY($${params.length}::uuid[])`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const rows = await runSql(
      `SELECT m.status, COUNT(*)::int AS count FROM maintenance_requests m ${whereClause} GROUP BY m.status`,
      params,
    );
    const priorityRows = await runSql(
      `SELECT m.priority, COUNT(*)::int AS count FROM maintenance_requests m ${whereClause} GROUP BY m.priority`,
      params,
    );
    const categoryRows = await runSql(
      `SELECT m.category, COUNT(*)::int AS count FROM maintenance_requests m ${whereClause} GROUP BY m.category`,
      params,
    );
    const costRow = await runSql(
      `SELECT COALESCE(SUM(m.actual_cost), 0)::numeric AS total_cost FROM maintenance_requests m ${whereClause}`,
      params,
    );
    const byStatus: Record<string, number> = {};
    let total = 0;
    for (const r of rows) {
      byStatus[String(r['status'])] = Number(r['count'] ?? 0);
      total += Number(r['count'] ?? 0);
    }
    return {
      total,
      byStatus,
      byPriority: Object.fromEntries(
        priorityRows.map((r) => [
          String(r['priority']),
          Number(r['count'] ?? 0),
        ]),
      ),
      byCategory: Object.fromEntries(
        categoryRows.map((r) => [
          String(r['category']),
          Number(r['count'] ?? 0),
        ]),
      ),
      totalActualCost: Number(costRow[0]?.['total_cost'] ?? 0),
    };
  }
}
