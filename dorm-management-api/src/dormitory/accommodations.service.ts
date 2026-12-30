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
  GenerateBedsDto,
  UpdateBedDto,
  UpdateBuildingDto,
  UpdateFloorDto,
  UpdateRoomDto,
} from './dto/accommodation.dto.js';

export interface Actor {
  userId: string;
  role: string;
}

const BUILDING_STATUSES = ['ACTIVE', 'INACTIVE', 'MAINTENANCE'];
const FLOOR_STATUSES = ['ACTIVE', 'INACTIVE', 'MAINTENANCE'];
const ROOM_STATUSES = [
  'ACTIVE',
  'AVAILABLE',
  'PARTIALLY_OCCUPIED',
  'FULL',
  'RESERVED',
  'MAINTENANCE',
  'INACTIVE',
];
const BED_STATUSES = [
  'AVAILABLE',
  'OCCUPIED',
  'RESERVED',
  'MAINTENANCE',
  'INACTIVE',
];

/** Audit log helper: writes one immutable row inside the caller's transaction. */
async function audit(
  run: (
    query: string,
    params?: unknown[],
  ) => Promise<Record<string, unknown>[]>,
  userId: string,
  action: string,
  entity: string,
  entityId: string,
  metadata: Record<string, unknown>,
): Promise<void> {
  await run(
    `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
     VALUES ($1, $2, $3, $4, $5::jsonb)`,
    [userId, action, entity, entityId, JSON.stringify(metadata)],
  );
}

@Injectable()
export class AccommodationsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  // =========================================================================
  // Access control helpers
  // =========================================================================

  private isGlobalAdmin(role: string): boolean {
    return role === 'ADMIN' || role === 'DIRECTOR';
  }

  async assertBuildingAccess(buildingId: string, actor: Actor): Promise<void> {
    if (this.isGlobalAdmin(actor.role)) return;
    if (actor.role === 'SUPERVISOR') {
      const rows = await runSql(
        `SELECT 1 FROM supervisor_building_assignments
         WHERE supervisor_id = $1::uuid AND building_id = $2::uuid AND is_active = TRUE LIMIT 1`,
        [actor.userId, buildingId],
      );
      if (!rows[0])
        throw new ForbiddenException('You are not assigned to this building');
      return;
    }
    if (actor.role === 'PROCTOR') {
      const rows = await runSql(
        `SELECT 1 FROM proctor_building_assignments
         WHERE proctor_id = $1::uuid AND building_id = $2::uuid AND is_active = TRUE LIMIT 1`,
        [actor.userId, buildingId],
      );
      if (!rows[0])
        throw new ForbiddenException('You are not assigned to this building');
      return;
    }
    throw new ForbiddenException('Access denied');
  }

  /** Building ids the actor is allowed to see, or null for unrestricted. */
  private async scopedBuildingIds(actor?: Actor): Promise<string[] | null> {
    if (!actor || this.isGlobalAdmin(actor.role)) return null;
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

  private assertRole(actor: Actor, allowed: string[]): void {
    if (!allowed.includes(actor.role)) {
      throw new ForbiddenException(
        'You do not have permission for this operation',
      );
    }
  }

  // =========================================================================
  // BUILDINGS
  // =========================================================================

  async createBuilding(body: Record<string, unknown>, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    const name = String(body['name'] ?? '').trim();
    const code = String(body['code'] ?? '')
      .trim()
      .toUpperCase();
    if (name.length < 2)
      throw new BadRequestException('Building name is required');
    if (code.length < 2)
      throw new BadRequestException('Building code is required');

    const status = String(body['status'] ?? 'ACTIVE').toUpperCase();
    if (!BUILDING_STATUSES.includes(status)) {
      throw new BadRequestException(`Invalid status '${status}'`);
    }
    const gender = body['gender'] ? String(body['gender']).toUpperCase() : null;
    if (gender && !['MALE', 'FEMALE', 'MIXED'].includes(gender)) {
      throw new BadRequestException(
        "gender must be 'MALE', 'FEMALE' or 'MIXED'",
      );
    }

    return runInTx(async (tx) => {
      const existing = await tx(
        `SELECT id FROM buildings WHERE code = $1 LIMIT 1`,
        [code],
      );
      if (existing[0]) {
        throw new ConflictException(
          `Building with code '${code}' already exists`,
        );
      }
      const rows = await tx(
        `INSERT INTO buildings
           (name, code, gender, campus, building_type, number_of_floors,
            description, image_url, status, is_active, is_accessible)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
         RETURNING *`,
        [
          name,
          code,
          gender,
          body['campus'] ? String(body['campus']).trim() : null,
          body['buildingType']
            ? String(body['buildingType']).trim().toUpperCase()
            : 'DORMITORY',
          body['numberOfFloors'] != null
            ? Number(body['numberOfFloors'])
            : null,
          body['description'] ? String(body['description']) : null,
          body['imageUrl'] ? String(body['imageUrl']) : null,
          status,
          status === 'ACTIVE',
          body['isAccessible'] === true,
        ],
      );
      const id = String(rows[0]['id']);
      if (body['supervisorId']) {
        await this.assignSupervisorInTx(
          tx,
          id,
          String(body['supervisorId']),
          actor,
        );
      }
      await audit(tx, actor.userId, 'BUILDING_CREATE', 'buildings', id, {
        name,
        code,
      });
      return this.getBuildingDetailsInTx(tx, id);
    });
  }

  async listBuildings(
    actor: Actor,
    query: {
      search?: string;
      status?: string;
      campus?: string;
      gender?: string;
      page?: number;
      limit?: number;
      sortBy?: string;
      sortOrder?: string;
    },
  ) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(100, Math.max(1, query.limit ?? 20));
    const offset = (page - 1) * limit;
    const params: unknown[] = [];
    const where: string[] = [];
    const scope = await this.scopedBuildingIds(actor);
    if (scope !== null) {
      if (scope.length === 0) return { items: [], total: 0, page, limit };
      params.push(scope);
      where.push(`b.id = ANY($${params.length}::uuid[])`);
    }
    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      where.push(
        `(b.name ILIKE $${params.length} OR b.code ILIKE $${params.length} OR COALESCE(b.campus,'') ILIKE $${params.length})`,
      );
    }
    if (query.status) {
      params.push(query.status.toUpperCase());
      where.push(`b.status = $${params.length}`);
    }
    if (query.campus) {
      params.push(`%${query.campus}%`);
      where.push(`b.campus ILIKE $${params.length}`);
    }
    if (query.gender) {
      params.push(query.gender.toUpperCase());
      where.push(`COALESCE(b.gender,'MIXED') = $${params.length}`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const allowedSort: Record<string, string> = {
      name: 'b.name',
      code: 'b.code',
      campus: 'b.campus',
      status: 'b.status',
      occupancy: 'occupancy_percent',
      floors: 'floor_count',
    };
    const sortCol = allowedSort[query.sortBy ?? ''] ?? 'b.code';
    const sortOrder =
      query.sortOrder?.toUpperCase() === 'DESC' ? 'DESC' : 'ASC';

    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total FROM buildings b ${whereClause}`,
      params,
    );
    const dataParams = [...params, limit, offset];
    const items = await runSql(
      `SELECT b.id, b.name, b.code, b.campus, b.building_type, b.gender,
              b.number_of_floors, b.description, b.image_url, b.status,
              b.is_active, b.is_accessible, b.min_year_of_study, b.max_year_of_study,
              b.created_at, b.updated_at,
              COUNT(DISTINCT f.id)::int AS floor_count,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'RESERVED')::int AS reserved_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds,
              CASE WHEN COUNT(bd.id) = 0 THEN 0
                   ELSE ROUND(100.0 * COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED') / COUNT(bd.id), 1)
              END AS occupancy_percent,
              (SELECT u.email FROM supervisor_building_assignments sba
               INNER JOIN users u ON u.id = sba.supervisor_id
               WHERE sba.building_id = b.id AND sba.is_active = TRUE
               ORDER BY sba.assigned_at DESC LIMIT 1) AS supervisor_email,
              (SELECT sba.supervisor_id FROM supervisor_building_assignments sba
               WHERE sba.building_id = b.id AND sba.is_active = TRUE
               ORDER BY sba.assigned_at DESC LIMIT 1) AS supervisor_id
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${whereClause}
       GROUP BY b.id
       ORDER BY ${sortCol} ${sortOrder}, b.code ASC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );
    return {
      items: items.map((row) => this.mapBuildingRow(row)),
      total: Number(countRows[0]?.['total'] ?? 0),
      page,
      limit,
      totalPages: Math.ceil(Number(countRows[0]?.['total'] ?? 0) / limit),
    };
  }

  private mapBuildingRow(row: Record<string, unknown>) {
    const totalBeds = Number(row['total_beds'] ?? 0);
    const occupied = Number(row['occupied_beds'] ?? 0);
    return {
      id: String(row['id']),
      name: String(row['name'] ?? ''),
      code: String(row['code'] ?? ''),
      campus: row['campus'] ? String(row['campus']) : null,
      buildingType: String(row['building_type'] ?? 'DORMITORY'),
      gender: row['gender'] ? String(row['gender']) : 'MIXED',
      numberOfFloors:
        row['number_of_floors'] == null
          ? Number(row['floor_count'] ?? 0)
          : Number(row['number_of_floors']),
      floorCount: Number(row['floor_count'] ?? 0),
      roomCount: Number(row['room_count'] ?? 0),
      totalRooms: Number(row['room_count'] ?? 0),
      totalBeds,
      capacity: totalBeds,
      occupiedBeds: occupied,
      availableBeds: Number(row['available_beds'] ?? 0),
      reservedBeds: Number(row['reserved_beds'] ?? 0),
      maintenanceBeds: Number(row['maintenance_beds'] ?? 0),
      availableCapacity: Math.max(0, totalBeds - occupied),
      occupancyPercentage: Number(row['occupancy_percent'] ?? 0),
      status: String(row['status'] ?? 'ACTIVE'),
      isActive: row['is_active'] !== false,
      isAccessible: row['is_accessible'] === true,
      description: row['description'] ? String(row['description']) : null,
      imageUrl: row['image_url'] ? String(row['image_url']) : null,
      supervisorId: row['supervisor_id'] ? String(row['supervisor_id']) : null,
      supervisorEmail: row['supervisor_email']
        ? String(row['supervisor_email'])
        : null,
      minYearOfStudy:
        row['min_year_of_study'] == null
          ? null
          : Number(row['min_year_of_study']),
      maxYearOfStudy:
        row['max_year_of_study'] == null
          ? null
          : Number(row['max_year_of_study']),
      createdAt: row['created_at'] ? String(row['created_at']) : null,
      updatedAt: row['updated_at'] ? String(row['updated_at']) : null,
    };
  }

  async getBuildingDetails(buildingId: string, actor: Actor) {
    await this.assertBuildingAccess(buildingId, actor);
    return runInTx(async (tx) => this.getBuildingDetailsInTx(tx, buildingId));
  }

  private async getBuildingDetailsInTx(
    run: (q: string, p?: unknown[]) => Promise<Record<string, unknown>[]>,
    buildingId: string,
  ) {
    const rows = await run(
      `SELECT b.*,
              COUNT(DISTINCT f.id)::int AS floor_count,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'RESERVED')::int AS reserved_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds,
              CASE WHEN COUNT(bd.id) = 0 THEN 0
                   ELSE ROUND(100.0 * COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED') / COUNT(bd.id), 1)
              END AS occupancy_percent,
              (SELECT sba.supervisor_id FROM supervisor_building_assignments sba
               WHERE sba.building_id = b.id AND sba.is_active = TRUE
               ORDER BY sba.assigned_at DESC LIMIT 1) AS supervisor_id,
              (SELECT u.email FROM users u WHERE u.id = (
                SELECT sba.supervisor_id FROM supervisor_building_assignments sba
                WHERE sba.building_id = b.id AND sba.is_active = TRUE
                ORDER BY sba.assigned_at DESC LIMIT 1)) AS supervisor_email
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       WHERE b.id = $1
       GROUP BY b.id`,
      [buildingId],
    );
    if (!rows[0]) throw new NotFoundException('Building not found');
    const building = this.mapBuildingRow(rows[0]);

    const floors = await run(
      `SELECT f.id, f.number, f.name, f.status, f.building_id,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds
       FROM floors f
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       WHERE f.building_id = $1
       GROUP BY f.id
       ORDER BY f.number ASC`,
      [buildingId],
    );
    const rooms = await run(
      `SELECT r.id, r.room_number, r.name, r.room_type, r.capacity, r.status,
              r.gender_restriction, r.is_accessible, f.id AS floor_id, f.number AS floor_number,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       LEFT JOIN beds bd ON bd.room_id = r.id
       WHERE f.building_id = $1
       GROUP BY r.id, f.id
       ORDER BY f.number ASC, r.room_number ASC`,
      [buildingId],
    );
    return {
      ...building,
      floors: floors.map((f) => ({
        id: String(f['id']),
        buildingId: String(f['building_id']),
        number: Number(f['number']),
        name: f['name'] ? String(f['name']) : null,
        status: String(f['status'] ?? 'ACTIVE'),
        roomCount: Number(f['room_count'] ?? 0),
        totalBeds: Number(f['total_beds'] ?? 0),
        occupiedBeds: Number(f['occupied_beds'] ?? 0),
        availableBeds: Number(f['available_beds'] ?? 0),
        occupancyPercentage:
          Number(f['total_beds'] ?? 0) === 0
            ? 0
            : Number(
                (
                  (Number(f['occupied_beds'] ?? 0) / Number(f['total_beds'])) *
                  100
                ).toFixed(1),
              ),
      })),
      rooms: rooms.map((r) => ({
        id: String(r['id']),
        roomNumber: String(r['room_number']),
        name: r['name'] ? String(r['name']) : null,
        roomType: String(r['room_type']),
        capacity: Number(r['capacity']),
        status: this.computeRoomStatus(r),
        floorId: String(r['floor_id']),
        floorNumber: Number(r['floor_number']),
        totalBeds: Number(r['total_beds'] ?? 0),
        occupiedBeds: Number(r['occupied_beds'] ?? 0),
        availableBeds: Number(r['available_beds'] ?? 0),
        maintenanceBeds: Number(r['maintenance_beds'] ?? 0),
        genderRestriction: r['gender_restriction']
          ? String(r['gender_restriction'])
          : null,
        isAccessible: r['is_accessible'] === true,
      })),
    };
  }

  async updateBuilding(
    buildingId: string,
    dto: UpdateBuildingDto,
    actor: Actor,
  ) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    const before = await runSql(
      `SELECT id, name, code, status FROM buildings WHERE id = $1`,
      [buildingId],
    );
    if (!before[0]) throw new NotFoundException('Building not found');

    const sets: string[] = [];
    const params: unknown[] = [];
    const push = (column: string, value: unknown) => {
      if (value === undefined) return;
      params.push(value);
      sets.push(`${column} = $${params.length}`);
    };
    push('name', dto.name?.trim());
    push('code', dto.code?.trim().toUpperCase());
    push('campus', dto.campus?.trim());
    push('building_type', dto.buildingType?.trim().toUpperCase());
    push('gender', dto.gender);
    push('number_of_floors', dto.numberOfFloors);
    push('description', dto.description);
    push('image_url', dto.imageUrl);
    if (dto.status !== undefined) {
      if (!BUILDING_STATUSES.includes(dto.status)) {
        throw new BadRequestException(`Invalid status '${dto.status}'`);
      }
      push('status', dto.status);
      push('is_active', dto.status === 'ACTIVE');
    }
    if (dto.isActive !== undefined) {
      push('is_active', dto.isActive);
      if (dto.status === undefined) {
        push('status', dto.isActive ? 'ACTIVE' : 'INACTIVE');
      }
    }
    push('is_accessible', dto.isAccessible);
    if (sets.length === 0 && dto.supervisorId === undefined) {
      throw new BadRequestException('No fields to update');
    }
    sets.push('updated_at = NOW()');
    params.push(buildingId);
    await runInTx(async (tx) => {
      if (sets.length > 1) {
        await tx(
          `UPDATE buildings SET ${sets.join(', ')} WHERE id = $${params.length}`,
          params,
        );
      }
      if (dto.supervisorId !== undefined) {
        await this.assignSupervisorInTx(
          tx,
          buildingId,
          dto.supervisorId,
          actor,
        );
      }
      await audit(
        tx,
        actor.userId,
        'BUILDING_UPDATE',
        'buildings',
        buildingId,
        {
          changes: dto as unknown as Record<string, unknown>,
        },
      );
    });
    return this.getBuildingDetails(buildingId, actor);
  }

  async deleteBuilding(buildingId: string, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    return runInTx(async (tx) => {
      const building = await tx(
        `SELECT id, name, code FROM buildings WHERE id = $1 FOR UPDATE`,
        [buildingId],
      );
      if (!building[0]) throw new NotFoundException('Building not found');

      // Dependency validation: occupied allocations or existing structure block deletion.
      const deps = await tx(
        `SELECT
           (SELECT COUNT(*)::int FROM allocations a
              INNER JOIN beds bd ON bd.id = a.bed_id
              INNER JOIN rooms r ON r.id = bd.room_id
              INNER JOIN floors f ON f.id = r.floor_id
            WHERE f.building_id = $1 AND a.status IN ('ACTIVE','PENDING')) AS active_allocations,
           (SELECT COUNT(*)::int FROM rooms r
              INNER JOIN floors f2 ON f2.id = r.floor_id
            WHERE f2.building_id = $1) AS rooms,
           (SELECT COUNT(*)::int FROM beds bd
              INNER JOIN rooms r2 ON r2.id = bd.room_id
              INNER JOIN floors f3 ON f3.id = r2.floor_id
            WHERE f3.building_id = $1) AS beds,
           (SELECT COUNT(*)::int FROM furniture_assets a2
            WHERE a2.building_id = $1) AS assets`,
        [buildingId],
      );
      const d = deps[0] ?? {};
      const activeAlloc = Number(d['active_allocations'] ?? 0);
      const rooms = Number(d['rooms'] ?? 0);
      const beds = Number(d['beds'] ?? 0);
      if (activeAlloc > 0) {
        throw new ConflictException(
          `Cannot delete building '${building[0]['name']}': ${activeAlloc} active allocation(s) still reference its beds`,
        );
      }
      if (rooms > 0 || beds > 0) {
        throw new ConflictException(
          `Cannot delete building '${building[0]['name']}': it still contains ${rooms} room(s) and ${beds} bed(s). Remove them first.`,
        );
      }
      const assets = Number(d['assets'] ?? 0);
      if (assets > 0) {
        throw new ConflictException(
          `Cannot delete building '${building[0]['name']}': ${assets} furniture/equipment asset(s) are assigned to it`,
        );
      }
      // Archive instead of hard delete when history exists, else delete.
      const allocations = await tx(
        `SELECT COUNT(*)::int AS c FROM allocations a
           INNER JOIN beds bd ON bd.id = a.bed_id
           INNER JOIN rooms r ON r.id = bd.room_id
           INNER JOIN floors f ON f.id = r.floor_id
           WHERE f.building_id = $1`,
        [buildingId],
      );
      if (Number(allocations[0]?.['c'] ?? 0) > 0) {
        await tx(
          `UPDATE buildings SET status = 'INACTIVE', is_active = FALSE, updated_at = NOW() WHERE id = $1`,
          [buildingId],
        );
        await audit(
          tx,
          actor.userId,
          'BUILDING_DEACTIVATE',
          'buildings',
          buildingId,
          {
            reason: 'Historical allocations exist; archive instead of delete',
          },
        );
        return { id: buildingId, deleted: false, archived: true };
      }
      await tx(`DELETE FROM buildings WHERE id = $1`, [buildingId]);
      await audit(
        tx,
        actor.userId,
        'BUILDING_DELETE',
        'buildings',
        buildingId,
        {
          name: building[0]['name'],
          code: building[0]['code'],
        },
      );
      return { id: buildingId, deleted: true, archived: false };
    });
  }

  async assignSupervisor(
    buildingId: string,
    supervisorId: string,
    actor: Actor,
  ) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    await runInTx(async (tx) => {
      const building = await tx(`SELECT id FROM buildings WHERE id = $1`, [
        buildingId,
      ]);
      if (!building[0]) throw new NotFoundException('Building not found');
      await this.assignSupervisorInTx(tx, buildingId, supervisorId, actor);
      await audit(
        tx,
        actor.userId,
        'BUILDING_SUPERVISOR_ASSIGN',
        'buildings',
        buildingId,
        {
          supervisorId,
        },
      );
    });
    return { buildingId, supervisorId };
  }

  private async assignSupervisorInTx(
    tx: (q: string, p?: unknown[]) => Promise<Record<string, unknown>[]>,
    buildingId: string,
    supervisorId: string | null,
    actor: Actor,
  ): Promise<void> {
    await tx(
      `UPDATE supervisor_building_assignments
       SET is_active = FALSE
       WHERE building_id = $1 AND is_active = TRUE`,
      [buildingId],
    );
    if (!supervisorId) return;
    const sup = await tx(
      `SELECT u.id FROM users u INNER JOIN roles r ON r.id = u.role_id
       WHERE u.id = $1::uuid LIMIT 1`,
      [supervisorId],
    );
    if (!sup[0]) throw new NotFoundException('Supervisor user not found');
    await tx(
      `INSERT INTO supervisor_building_assignments (supervisor_id, building_id, is_active)
       VALUES ($1::uuid, $2::uuid, TRUE)
       ON CONFLICT (supervisor_id, building_id)
       DO UPDATE SET is_active = TRUE, assigned_at = NOW()`,
      [supervisorId, buildingId],
    );
    void actor;
  }

  async buildingStats(actor: Actor) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    const where: string[] = [];
    if (scope !== null) {
      if (scope.length === 0) {
        return {
          totalBuildings: 0,
          activeBuildings: 0,
          totalFloors: 0,
          totalRooms: 0,
          totalBeds: 0,
          occupiedBeds: 0,
          availableBeds: 0,
          reservedBeds: 0,
          maintenanceBeds: 0,
          occupancyPercentage: 0,
        };
      }
      params.push(scope);
      where.push(`b.id = ANY($${params.length}::uuid[])`);
    }
    const rows = await runSql(
      `SELECT COUNT(*)::int AS total_buildings,
              COUNT(*) FILTER (WHERE b.status = 'ACTIVE')::int AS active_buildings,
              (SELECT COUNT(*)::int FROM floors f WHERE f.building_id IN (
                 SELECT b2.id FROM buildings b2 ${where.length ? `WHERE b2.id = ANY($1::uuid[])` : ''}
               )) AS total_floors,
              (SELECT COUNT(*)::int FROM rooms r INNER JOIN floors f2 ON f2.id = r.floor_id
               WHERE f2.building_id IN (
                 SELECT b3.id FROM buildings b3 ${where.length ? `WHERE b3.id = ANY($1::uuid[])` : ''}
               )) AS total_rooms,
              (SELECT COUNT(bd.id)::int FROM beds bd
                INNER JOIN rooms r2 ON r2.id = bd.room_id
                INNER JOIN floors f3 ON f3.id = r2.floor_id
                WHERE f3.building_id IN (
                  SELECT b4.id FROM buildings b4 ${where.length ? `WHERE b4.id = ANY($1::uuid[])` : ''}
                )) AS total_beds,
              (SELECT COUNT(bd.id)::int FROM beds bd
                INNER JOIN rooms r3 ON r3.id = bd.room_id
                INNER JOIN floors f4 ON f4.id = r3.floor_id
                WHERE bd.status = 'OCCUPIED' AND f4.building_id IN (
                  SELECT b5.id FROM buildings b5 ${where.length ? `WHERE b5.id = ANY($1::uuid[])` : ''}
                )) AS occupied_beds,
              (SELECT COUNT(bd.id)::int FROM beds bd
                INNER JOIN rooms r4 ON r4.id = bd.room_id
                INNER JOIN floors f5 ON f5.id = r4.floor_id
                WHERE bd.status = 'AVAILABLE' AND f5.building_id IN (
                  SELECT b6.id FROM buildings b6 ${where.length ? `WHERE b6.id = ANY($1::uuid[])` : ''}
                )) AS available_beds,
              (SELECT COUNT(bd.id)::int FROM beds bd
                INNER JOIN rooms r5 ON r5.id = bd.room_id
                INNER JOIN floors f6 ON f6.id = r5.floor_id
                WHERE bd.status = 'RESERVED' AND f6.building_id IN (
                  SELECT b7.id FROM buildings b7 ${where.length ? `WHERE b7.id = ANY($1::uuid[])` : ''}
                )) AS reserved_beds,
              (SELECT COUNT(bd.id)::int FROM beds bd
                INNER JOIN rooms r6 ON r6.id = bd.room_id
                INNER JOIN floors f7 ON f7.id = r6.floor_id
                WHERE bd.status = 'MAINTENANCE' AND f7.building_id IN (
                  SELECT b8.id FROM buildings b8 ${where.length ? `WHERE b8.id = ANY($1::uuid[])` : ''}
                )) AS maintenance_beds
       FROM buildings b ${where.length ? `WHERE ${where.join(' AND ')}` : ''}`,
      params,
    );
    const r = rows[0] ?? {};
    const totalBeds = Number(r['total_beds'] ?? 0);
    const occupiedBeds = Number(r['occupied_beds'] ?? 0);
    return {
      totalBuildings: Number(r['total_buildings'] ?? 0),
      activeBuildings: Number(r['active_buildings'] ?? 0),
      totalFloors: Number(r['total_floors'] ?? 0),
      totalRooms: Number(r['total_rooms'] ?? 0),
      totalBeds,
      occupiedBeds,
      availableBeds: Number(r['available_beds'] ?? 0),
      reservedBeds: Number(r['reserved_beds'] ?? 0),
      maintenanceBeds: Number(r['maintenance_beds'] ?? 0),
      occupancyPercentage:
        totalBeds === 0
          ? 0
          : Number(((occupiedBeds / totalBeds) * 100).toFixed(1)),
    };
  }

  // =========================================================================
  // FLOORS
  // =========================================================================

  async listFloors(actor: Actor, buildingId?: string) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    const where: string[] = [];
    if (buildingId) {
      await this.assertBuildingAccess(buildingId, actor);
      params.push(buildingId);
      where.push(`f.building_id = $${params.length}::uuid`);
    } else if (scope !== null) {
      if (scope.length === 0) return [];
      params.push(scope);
      where.push(`f.building_id = ANY($${params.length}::uuid[])`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const rows = await runSql(
      `SELECT f.id, f.building_id, f.number, f.name, f.status,
              b.code AS building_code, b.name AS building_name,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
       FROM floors f
       INNER JOIN buildings b ON b.id = f.building_id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${whereClause}
       GROUP BY f.id, b.id
       ORDER BY b.code ASC, f.number ASC`,
      params,
    );
    return rows.map((f) => ({
      id: String(f['id']),
      buildingId: String(f['building_id']),
      buildingCode: String(f['building_code'] ?? ''),
      buildingName: String(f['building_name'] ?? ''),
      number: Number(f['number']),
      name: f['name'] ? String(f['name']) : null,
      status: String(f['status'] ?? 'ACTIVE'),
      roomCount: Number(f['room_count'] ?? 0),
      totalBeds: Number(f['total_beds'] ?? 0),
      occupiedBeds: Number(f['occupied_beds'] ?? 0),
      availableBeds: Number(f['available_beds'] ?? 0),
      maintenanceBeds: Number(f['maintenance_beds'] ?? 0),
      occupancyPercentage:
        Number(f['total_beds'] ?? 0) === 0
          ? 0
          : Number(
              (
                (Number(f['occupied_beds'] ?? 0) / Number(f['total_beds'])) *
                100
              ).toFixed(1),
            ),
    }));
  }

  async createFloor(
    body: {
      buildingId: string;
      number: number;
      name?: string;
      status?: string;
    },
    actor: Actor,
  ) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    const building = await runSql(
      `SELECT id, building_type, gender FROM buildings WHERE id = $1`,
      [body.buildingId],
    );
    if (!building[0]) throw new NotFoundException('Building not found');
    if (!this.isGlobalAdmin(actor.role)) {
      await this.assertBuildingAccess(body.buildingId, actor);
    }
    const status = (body.status ?? 'ACTIVE').toUpperCase();
    if (!FLOOR_STATUSES.includes(status))
      throw new BadRequestException('Invalid floor status');
    const existing = await runSql(
      `SELECT id FROM floors WHERE building_id = $1 AND number = $2`,
      [body.buildingId, body.number],
    );
    if (existing[0])
      throw new ConflictException(
        `Floor ${body.number} already exists in this building`,
      );
    const rows = await runSql(
      `INSERT INTO floors (building_id, number, name, status)
       VALUES ($1, $2, $3, $4)
       RETURNING id, building_id, number, name, status`,
      [body.buildingId, body.number, body.name?.trim() || null, status],
    );
    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'FLOOR_CREATE', 'floors', $2, $3::jsonb)`,
      [actor.userId, String(rows[0]['id']), JSON.stringify(body)],
    );
    return rows[0];
  }

  async updateFloor(floorId: string, dto: UpdateFloorDto, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    const rows = await runSql(
      `SELECT f.id, f.building_id FROM floors f WHERE f.id = $1`,
      [floorId],
    );
    if (!rows[0]) throw new NotFoundException('Floor not found');
    if (!this.isGlobalAdmin(actor.role)) {
      await this.assertBuildingAccess(String(rows[0]['building_id']), actor);
    }
    const sets: string[] = [];
    const params: unknown[] = [];
    if (dto.number !== undefined) {
      params.push(dto.number);
      sets.push(`number = $${params.length}`);
    }
    if (dto.name !== undefined) {
      params.push(dto.name);
      sets.push(`name = $${params.length}`);
    }
    if (dto.status !== undefined) {
      if (!FLOOR_STATUSES.includes(dto.status))
        throw new BadRequestException('Invalid floor status');
      params.push(dto.status);
      sets.push(`status = $${params.length}`);
    }
    if (sets.length === 0) throw new BadRequestException('No fields to update');
    sets.push('updated_at = NOW()');
    params.push(floorId);
    const updated = await runSql(
      `UPDATE floors SET ${sets.join(', ')} WHERE id = $${params.length}
       RETURNING id, building_id, number, name, status`,
      params,
    );
    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'FLOOR_UPDATE', 'floors', $2, $3::jsonb)`,
      [actor.userId, floorId, JSON.stringify(dto)],
    );
    return updated[0];
  }

  async deleteFloor(floorId: string, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    return runInTx(async (tx) => {
      const floor = await tx(
        `SELECT id, building_id, number FROM floors WHERE id = $1 FOR UPDATE`,
        [floorId],
      );
      if (!floor[0]) throw new NotFoundException('Floor not found');
      const rooms = await tx(
        `SELECT COUNT(*)::int AS c FROM rooms WHERE floor_id = $1`,
        [floorId],
      );
      if (Number(rooms[0]?.['c'] ?? 0) > 0) {
        throw new ConflictException(
          `Cannot delete floor ${floor[0]['number']}: it still has ${rooms[0]['c']} room(s)`,
        );
      }
      const allocs = await tx(
        `SELECT COUNT(*)::int AS c FROM allocations a
           INNER JOIN beds bd ON bd.id = a.bed_id
           INNER JOIN rooms r ON r.id = bd.room_id
           WHERE r.floor_id = $1 AND a.status IN ('ACTIVE','PENDING')`,
        [floorId],
      );
      if (Number(allocs[0]?.['c'] ?? 0) > 0) {
        throw new ConflictException('Floor has active allocations');
      }
      await tx(`DELETE FROM floors WHERE id = $1`, [floorId]);
      await audit(tx, actor.userId, 'FLOOR_DELETE', 'floors', floorId, {
        buildingId: floor[0]['building_id'],
        number: floor[0]['number'],
      });
      return { id: floorId, deleted: true };
    });
  }

  // =========================================================================
  // ROOMS
  // =========================================================================

  private computeRoomStatus(row: Record<string, unknown>): string {
    const explicit = row['status']
      ? String(row['status']).toUpperCase()
      : 'ACTIVE';
    if (explicit === 'INACTIVE' || explicit === 'MAINTENANCE') return explicit;
    const capacity = Number(row['capacity'] ?? 0);
    const totalBeds = Number(row['total_beds'] ?? 0);
    const occupied = Number(row['occupied_beds'] ?? 0);
    const reserved = Number(row['reserved_beds'] ?? 0);
    const maintenance = Number(row['maintenance_beds'] ?? 0);
    if (maintenance > 0 && occupied === 0 && reserved === 0)
      return 'MAINTENANCE';
    if (capacity > 0 && occupied >= capacity) return 'FULL';
    if (reserved > 0 && occupied === 0) return 'RESERVED';
    if (occupied > 0) return 'PARTIALLY_OCCUPIED';
    return 'AVAILABLE';
  }

  async listRooms(
    actor: Actor,
    query: {
      search?: string;
      buildingId?: string;
      floorId?: string;
      status?: string;
      roomType?: string;
      gender?: string;
      minCapacity?: number;
      maxCapacity?: number;
      page?: number;
      limit?: number;
      sortBy?: string;
      sortOrder?: string;
    },
  ) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(100, Math.max(1, query.limit ?? 20));
    const offset = (page - 1) * limit;
    const params: unknown[] = [];
    const where: string[] = [];
    const scope = await this.scopedBuildingIds(actor);
    if (scope !== null) {
      if (scope.length === 0)
        return { items: [], total: 0, page, limit, totalPages: 0 };
      params.push(scope);
      where.push(`b.id = ANY($${params.length}::uuid[])`);
    }
    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      where.push(
        `(r.room_number ILIKE $${params.length} OR COALESCE(r.name,'') ILIKE $${params.length} OR COALESCE(r.room_type,'') ILIKE $${params.length})`,
      );
    }
    if (query.buildingId) {
      params.push(query.buildingId);
      where.push(`b.id = $${params.length}::uuid`);
    }
    if (query.floorId) {
      params.push(query.floorId);
      where.push(`f.id = $${params.length}::uuid`);
    }
    if (query.roomType) {
      params.push(query.roomType.toUpperCase());
      where.push(`UPPER(REPLACE(r.room_type, ' ', '_')) = $${params.length}`);
    }
    if (query.gender) {
      params.push(query.gender.toUpperCase());
      where.push(
        `UPPER(COALESCE(r.gender_restriction, b.gender, 'MIXED')) = $${params.length}`,
      );
    }
    if (query.minCapacity) {
      params.push(query.minCapacity);
      where.push(`r.capacity >= $${params.length}`);
    }
    if (query.maxCapacity) {
      params.push(query.maxCapacity);
      where.push(`r.capacity <= $${params.length}`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const baseFrom = `
      FROM rooms r
      INNER JOIN floors f ON f.id = r.floor_id
      INNER JOIN buildings b ON b.id = f.building_id
      LEFT JOIN (
        SELECT room_id,
               COUNT(*)::int AS total_beds,
               COUNT(*) FILTER (WHERE status = 'OCCUPIED')::int AS occupied_beds,
               COUNT(*) FILTER (WHERE status = 'AVAILABLE')::int AS available_beds,
               COUNT(*) FILTER (WHERE status = 'RESERVED')::int AS reserved_beds,
               COUNT(*) FILTER (WHERE status = 'MAINTENANCE')::int AS maintenance_beds
        FROM beds GROUP BY room_id
      ) st ON st.room_id = r.id
    `;
    const statusComputed = `
      CASE
        WHEN r.status IN ('INACTIVE','MAINTENANCE') THEN r.status
        WHEN r.status = 'FULL' THEN 'FULL'
        WHEN r.status = 'RESERVED' THEN 'RESERVED'
        WHEN COALESCE(st.maintenance_beds, 0) > 0 AND COALESCE(st.occupied_beds,0)=0 AND COALESCE(st.reserved_beds,0)=0 THEN 'MAINTENANCE'
        WHEN COALESCE(st.occupied_beds, 0) >= r.capacity THEN 'FULL'
        WHEN COALESCE(st.reserved_beds, 0) > 0 AND COALESCE(st.occupied_beds,0)=0 THEN 'RESERVED'
        WHEN COALESCE(st.occupied_beds, 0) > 0 THEN 'PARTIALLY_OCCUPIED'
        ELSE 'AVAILABLE'
      END
    `;
    let extraWhere = whereClause;
    if (query.status) {
      params.push(query.status.toUpperCase());
      extraWhere = `${whereClause ? `${whereClause} AND` : 'WHERE'} (${statusComputed}) = $${params.length}`;
    }
    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total ${baseFrom} ${extraWhere}`,
      params,
    );
    const allowedSort: Record<string, string> = {
      roomNumber: 'r.room_number',
      capacity: 'r.capacity',
      floor: 'f.number',
      building: 'b.code',
      status: 'status',
      occupied: 'COALESCE(st.occupied_beds,0)',
    };
    const sortCol = allowedSort[query.sortBy ?? ''] ?? 'b.code';
    const sortOrder =
      query.sortOrder?.toUpperCase() === 'DESC' ? 'DESC' : 'ASC';
    const dataParams = [...params, limit, offset];
    const items = await runSql(
      `SELECT r.id, r.room_number, r.name, r.room_type, r.capacity, r.status AS stored_status,
              r.gender_restriction, r.description, r.image_url, r.is_active,
              r.is_accessible, r.special_needs, r.priority, r.created_at,
              f.id AS floor_id, f.number AS floor_number, f.name AS floor_name,
              b.id AS building_id, b.name AS building_name, b.code AS building_code,
              b.gender AS building_gender, b.status AS building_status,
              COALESCE(st.total_beds, 0)::int AS total_beds,
              COALESCE(st.occupied_beds, 0)::int AS occupied_beds,
              COALESCE(st.available_beds, 0)::int AS available_beds,
              COALESCE(st.reserved_beds, 0)::int AS reserved_beds,
              COALESCE(st.maintenance_beds, 0)::int AS maintenance_beds,
              ${statusComputed} AS status
       ${baseFrom}
       ${extraWhere}
       ORDER BY ${sortCol} ${sortOrder}, r.room_number ASC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);
    return {
      items: items.map((r) => this.mapRoomRow(r)),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  private mapRoomRow(r: Record<string, unknown>) {
    const capacity = Number(r['capacity'] ?? 0);
    const occupied = Number(r['occupied_beds'] ?? 0);
    const available = Number(r['available_beds'] ?? 0);
    return {
      id: String(r['id']),
      roomNumber: String(r['room_number']),
      name: r['name'] ? String(r['name']) : null,
      roomType: String(r['room_type']),
      capacity,
      floorId: String(r['floor_id']),
      floorNumber: Number(r['floor_number']),
      floorName: r['floor_name'] ? String(r['floor_name']) : null,
      buildingId: String(r['building_id']),
      buildingName: String(r['building_name'] ?? ''),
      buildingCode: String(r['building_code'] ?? ''),
      buildingGender: r['building_gender']
        ? String(r['building_gender'])
        : 'MIXED',
      genderRestriction: r['gender_restriction']
        ? String(r['gender_restriction'])
        : null,
      description: r['description'] ? String(r['description']) : null,
      imageUrl: r['image_url'] ? String(r['image_url']) : null,
      isActive: r['is_active'] !== false,
      isAccessible: r['is_accessible'] === true,
      specialNeeds: r['special_needs'] ? String(r['special_needs']) : null,
      priority: Number(r['priority'] ?? 0),
      totalBeds: Number(r['total_beds'] ?? 0),
      occupiedBeds: occupied,
      availableBeds: available,
      reservedBeds: Number(r['reserved_beds'] ?? 0),
      maintenanceBeds: Number(r['maintenance_beds'] ?? 0),
      occupancyPercentage:
        capacity === 0 ? 0 : Number(((occupied / capacity) * 100).toFixed(1)),
      status: String(r['status'] ?? 'AVAILABLE'),
      storedStatus: r['stored_status'] ? String(r['stored_status']) : 'ACTIVE',
      createdAt: r['created_at'] ? String(r['created_at']) : null,
    };
  }

  async createRoom(body: Record<string, unknown>, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    const floorId = String(body['floorId'] ?? '');
    const roomNumber = String(body['roomNumber'] ?? '').trim();
    if (!floorId || !roomNumber)
      throw new BadRequestException('floorId and roomNumber are required');
    const capacity = Number(body['capacity'] ?? 4);
    if (!Number.isInteger(capacity) || capacity < 1 || capacity > 20) {
      throw new BadRequestException('capacity must be between 1 and 20');
    }
    const floorRows = await runSql(
      `SELECT f.id, f.building_id, b.status AS building_status FROM floors f
       INNER JOIN buildings b ON b.id = f.building_id WHERE f.id = $1`,
      [floorId],
    );
    if (!floorRows[0]) throw new NotFoundException('Floor not found');
    if (!this.isGlobalAdmin(actor.role)) {
      await this.assertBuildingAccess(
        String(floorRows[0]['building_id']),
        actor,
      );
    }
    const existing = await runSql(
      `SELECT id FROM rooms WHERE floor_id = $1 AND room_number = $2`,
      [floorId, roomNumber],
    );
    if (existing[0])
      throw new ConflictException(
        `Room '${roomNumber}' already exists on this floor`,
      );
    const rows = await runSql(
      `INSERT INTO rooms
         (floor_id, room_number, name, room_type, capacity, gender_restriction,
          description, image_url, status, is_accessible, special_needs, priority)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
       RETURNING id, floor_id, room_number, name, room_type, capacity, status`,
      [
        floorId,
        roomNumber,
        body['name'] ? String(body['name']).trim() : null,
        body['roomType'] ? String(body['roomType']).trim() : 'STANDARD',
        capacity,
        body['genderRestriction']
          ? String(body['genderRestriction']).toUpperCase()
          : null,
        body['description'] ? String(body['description']) : null,
        body['imageUrl'] ? String(body['imageUrl']) : null,
        String(body['status'] ?? 'ACTIVE').toUpperCase(),
        body['isAccessible'] === true,
        body['specialNeeds'] ? String(body['specialNeeds']) : null,
        body['priority'] != null ? Number(body['priority']) : 0,
      ],
    );
    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'ROOM_CREATE', 'rooms', $2, $3::jsonb)`,
      [actor.userId, String(rows[0]['id']), JSON.stringify(body)],
    );
    return rows[0];
  }

  async getRoomDetails(roomId: string, actor: Actor) {
    const room = await runSql(
      `SELECT r.*, f.id AS floor_id, f.number AS floor_number, f.name AS floor_name,
              b.id AS building_id, b.name AS building_name, b.code AS building_code,
              b.gender AS building_gender
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       WHERE r.id = $1`,
      [roomId],
    );
    if (!room[0]) throw new NotFoundException('Room not found');
    const buildingId = String(room[0]['building_id']);
    await this.assertBuildingAccess(buildingId, actor);

    const bedRows = await runSql(
      `SELECT bd.id, bd.bed_number, bd.status, bd.bed_type, bd.is_accessible,
              bd.maintenance_status, bd.notes, bd.updated_at,
              a.id AS allocation_id, a.allocated_at, a.status AS allocation_status,
              s.id AS student_db_id, s.student_id AS student_code, s.full_name AS student_name,
              s.gender AS student_gender, s.year_of_study, d.name AS student_department
       FROM beds bd
       LEFT JOIN allocations a ON a.bed_id = bd.id AND a.status IN ('ACTIVE','PENDING')
       LEFT JOIN students s ON s.id = a.student_id
       LEFT JOIN departments d ON d.id = s.department_id
       WHERE bd.room_id = $1
       ORDER BY bd.bed_number ASC`,
      [roomId],
    );
    const beds = bedRows.map((b) => ({
      id: String(b['id']),
      bedNumber: String(b['bed_number']),
      status: String(b['status']),
      bedType: String(b['bed_type'] ?? 'STANDARD'),
      isAccessible: b['is_accessible'] === true,
      maintenanceStatus: String(b['maintenance_status'] ?? 'NONE'),
      notes: b['notes'] ? String(b['notes']) : null,
      allocationId: b['allocation_id'] ? String(b['allocation_id']) : null,
      allocatedAt: b['allocated_at'] ? String(b['allocated_at']) : null,
      studentDbId: b['student_db_id'] ? String(b['student_db_id']) : null,
      studentCode: b['student_code'] ? String(b['student_code']) : null,
      studentName: b['student_name'] ? String(b['student_name']) : null,
      studentGender: b['student_gender'] ? String(b['student_gender']) : null,
      yearOfStudy:
        b['year_of_study'] == null ? null : Number(b['year_of_study']),
      studentDepartment: b['student_department']
        ? String(b['student_department'])
        : null,
    }));

    const occupied = beds.filter((b) => b.status === 'OCCUPIED').length;
    const available = beds.filter((b) => b.status === 'AVAILABLE').length;
    const reserved = beds.filter((b) => b.status === 'RESERVED').length;
    const maintenance = beds.filter((b) => b.status === 'MAINTENANCE').length;
    const capacity = Number(room[0]['capacity']);

    return {
      room: this.mapRoomRow({
        ...room[0],
        total_beds: beds.length,
        occupied_beds: occupied,
        available_beds: available,
        reserved_beds: reserved,
        maintenance_beds: maintenance,
        status: this.computeRoomStatus({
          capacity,
          total_beds: beds.length,
          occupied_beds: occupied,
          reserved_beds: reserved,
          maintenance_beds: maintenance,
          status: room[0]['status'],
        }),
      }),
      beds,
      allocatedStudents: beds
        .filter((b) => b.studentDbId != null)
        .map((b) => ({
          studentDbId: b.studentDbId,
          studentCode: b.studentCode,
          fullName: b.studentName,
          gender: b.studentGender,
          yearOfStudy: b.yearOfStudy,
          department: b.studentDepartment,
          bedId: b.id,
          bedNumber: b.bedNumber,
          allocatedAt: b.allocatedAt,
          allocationId: b.allocationId,
        })),
      stats: {
        capacity,
        totalBeds: beds.length,
        occupiedBeds: occupied,
        availableBeds: available,
        reservedBeds: reserved,
        maintenanceBeds: maintenance,
      },
    };
  }

  async updateRoom(roomId: string, dto: UpdateRoomDto, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    const rows = await runSql(
      `SELECT r.id, r.capacity, f.building_id
       FROM rooms r INNER JOIN floors f ON f.id = r.floor_id WHERE r.id = $1`,
      [roomId],
    );
    if (!rows[0]) throw new NotFoundException('Room not found');
    if (!this.isGlobalAdmin(actor.role)) {
      await this.assertBuildingAccess(String(rows[0]['building_id']), actor);
    }
    if (dto.capacity !== undefined) {
      const bedCount = await runSql(
        `SELECT COUNT(*)::int AS c FROM beds WHERE room_id = $1`,
        [roomId],
      );
      if (Number(bedCount[0]?.['c'] ?? 0) > dto.capacity) {
        throw new ConflictException(
          `Capacity ${dto.capacity} is smaller than the ${bedCount[0]['c']} beds already in this room`,
        );
      }
    }
    const sets: string[] = [];
    const params: unknown[] = [];
    const push = (col: string, value: unknown) => {
      if (value === undefined) return;
      params.push(value);
      sets.push(`${col} = $${params.length}`);
    };
    push('room_number', dto.roomNumber?.trim());
    push('name', dto.name);
    push('room_type', dto.roomType);
    push('capacity', dto.capacity);
    push(
      'gender_restriction',
      dto.genderRestriction ? dto.genderRestriction.toUpperCase() : undefined,
    );
    push('description', dto.description);
    push('image_url', dto.imageUrl);
    push('is_accessible', dto.isAccessible);
    push('special_needs', dto.specialNeeds);
    push('priority', dto.priority);
    if (dto.status !== undefined) {
      if (dto.status === 'INACTIVE') {
        push('status', 'INACTIVE');
        push('is_active', false);
      } else if (dto.status === 'ACTIVE') {
        push('status', 'ACTIVE');
        push('is_active', true);
      } else if (dto.status === 'MAINTENANCE') {
        push('status', 'MAINTENANCE');
      } else {
        push('status', 'ACTIVE');
        push('is_active', true);
      }
    }
    if (sets.length === 0) throw new BadRequestException('No fields to update');
    sets.push('updated_at = NOW()');
    params.push(roomId);
    await runSql(
      `UPDATE rooms SET ${sets.join(', ')} WHERE id = $${params.length}`,
      params,
    );
    await runSql(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1, 'ROOM_UPDATE', 'rooms', $2, $3::jsonb)`,
      [actor.userId, roomId, JSON.stringify(dto)],
    );
    return this.getRoomDetails(roomId, actor);
  }

  async deleteRoom(roomId: string, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    return runInTx(async (tx) => {
      const rows = await tx(
        `SELECT r.id, r.room_number, r.capacity FROM rooms r WHERE r.id = $1 FOR UPDATE`,
        [roomId],
      );
      if (!rows[0]) throw new NotFoundException('Room not found');
      const allocs = await tx(
        `SELECT COUNT(*)::int AS c FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         WHERE bd.room_id = $1 AND a.status IN ('ACTIVE','PENDING')`,
        [roomId],
      );
      if (Number(allocs[0]?.['c'] ?? 0) > 0) {
        throw new ConflictException(
          `Cannot delete room ${rows[0]['room_number']}: ${allocs[0]['c']} active allocation(s) exist`,
        );
      }
      const beds = await tx(
        `SELECT COUNT(*)::int AS c FROM beds WHERE room_id = $1`,
        [roomId],
      );
      if (Number(beds[0]?.['c'] ?? 0) > 0) {
        throw new ConflictException(
          `Cannot delete room ${rows[0]['room_number']}: it still has ${beds[0]['c']} bed(s). Remove them first.`,
        );
      }
      const assets = await tx(
        `SELECT COUNT(*)::int AS c FROM furniture_assets WHERE room_id = $1`,
        [roomId],
      );
      if (Number(assets[0]?.['c'] ?? 0) > 0) {
        await tx(
          `UPDATE furniture_assets SET room_id = NULL, floor_id = NULL, updated_at = NOW() WHERE room_id = $1`,
          [roomId],
        );
      }
      const historical = await tx(
        `SELECT COUNT(*)::int AS c FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id WHERE bd.room_id = $1`,
        [roomId],
      );
      if (Number(historical[0]?.['c'] ?? 0) > 0) {
        await tx(
          `UPDATE rooms SET status = 'INACTIVE', is_active = FALSE, updated_at = NOW() WHERE id = $1`,
          [roomId],
        );
        await audit(tx, actor.userId, 'ROOM_DEACTIVATE', 'rooms', roomId, {
          reason: 'Historical allocations exist; archived instead of deleted',
        });
        return { id: roomId, deleted: false, archived: true };
      }
      await tx(`DELETE FROM rooms WHERE id = $1`, [roomId]);
      await audit(tx, actor.userId, 'ROOM_DELETE', 'rooms', roomId, {
        roomNumber: rows[0]['room_number'],
      });
      return { id: roomId, deleted: true, archived: false };
    });
  }

  /** Generates N beds inside a room, respecting the room capacity. */
  async generateBeds(roomId: string, dto: GenerateBedsDto, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    return runInTx(async (tx) => {
      const room = await tx(
        `SELECT r.id, r.room_number, r.capacity, r.is_accessible, f.building_id
         FROM rooms r INNER JOIN floors f ON f.id = r.floor_id WHERE r.id = $1 FOR UPDATE OF r`,
        [roomId],
      );
      if (!room[0]) throw new NotFoundException('Room not found');
      if (!this.isGlobalAdmin(actor.role)) {
        await this.assertBuildingAccess(String(room[0]['building_id']), actor);
      }
      const existing = await tx(
        `SELECT bed_number FROM beds WHERE room_id = $1 ORDER BY bed_number`,
        [roomId],
      );
      const existingNumbers = new Set(
        existing.map((e) => String(e['bed_number'])),
      );
      const capacity = Number(room[0]['capacity']);
      const requested = dto.count ?? capacity;
      if (existing.length + requested > capacity) {
        throw new ConflictException(
          `Room ${room[0]['room_number']} capacity is ${capacity}; it already has ${existing.length} bed(s). Cannot add ${requested}.`,
        );
      }
      const created: Record<string, unknown>[] = [];
      let nextNumber = 1;
      let createdCount = 0;
      while (createdCount < requested) {
        const candidate = String(nextNumber);
        nextNumber++;
        if (existingNumbers.has(candidate)) continue;
        const rows = await tx(
          `INSERT INTO beds (room_id, bed_number, status, bed_type, is_accessible)
           VALUES ($1, $2, 'AVAILABLE', $3, $4)
           ON CONFLICT (room_id, bed_number) DO NOTHING
           RETURNING id, room_id, bed_number, status, bed_type, is_accessible`,
          [
            roomId,
            candidate,
            dto.bedType ?? 'STANDARD',
            dto.accessible === true || room[0]['is_accessible'] === true,
          ],
        );
        if (rows[0]) created.push(rows[0]);
        createdCount++;
      }
      await audit(tx, actor.userId, 'BEDS_GENERATE', 'rooms', roomId, {
        count: created.length,
        bedType: dto.bedType ?? 'STANDARD',
      });
      return { roomId, created: created.length, beds: created };
    });
  }

  // =========================================================================
  // BEDS
  // =========================================================================

  async listBeds(
    actor: Actor,
    query: {
      buildingId?: string;
      floorId?: string;
      roomId?: string;
      status?: string;
      search?: string;
      bedType?: string;
      page?: number;
      limit?: number;
    },
  ) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(200, Math.max(1, query.limit ?? 50));
    const offset = (page - 1) * limit;
    const params: unknown[] = [];
    const where: string[] = [];
    const scope = await this.scopedBuildingIds(actor);
    if (scope !== null) {
      if (scope.length === 0) return { items: [], total: 0, page, limit };
      params.push(scope);
      where.push(`b.id = ANY($${params.length}::uuid[])`);
    }
    if (query.buildingId) {
      params.push(query.buildingId);
      where.push(`b.id = $${params.length}::uuid`);
    }
    if (query.floorId) {
      params.push(query.floorId);
      where.push(`f.id = $${params.length}::uuid`);
    }
    if (query.roomId) {
      params.push(query.roomId);
      where.push(`r.id = $${params.length}::uuid`);
    }
    if (query.status) {
      params.push(query.status.toUpperCase());
      where.push(`bd.status = $${params.length}`);
    }
    if (query.bedType) {
      params.push(query.bedType.toUpperCase());
      where.push(`bd.bed_type = $${params.length}`);
    }
    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      where.push(
        `(bd.bed_number ILIKE $${params.length} OR r.room_number ILIKE $${params.length} OR COALESCE(s.student_id,'') ILIKE $${params.length} OR COALESCE(s.full_name,'') ILIKE $${params.length})`,
      );
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const base = `
      FROM beds bd
      INNER JOIN rooms r ON r.id = bd.room_id
      INNER JOIN floors f ON f.id = r.floor_id
      INNER JOIN buildings b ON b.id = f.building_id
      LEFT JOIN allocations a ON a.bed_id = bd.id AND a.status IN ('ACTIVE','PENDING')
      LEFT JOIN students s ON s.id = a.student_id
    `;
    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total ${base} ${whereClause}`,
      params,
    );
    const dataParams = [...params, limit, offset];
    const rows = await runSql(
      `SELECT bd.id, bd.bed_number, bd.status, bd.bed_type, bd.is_accessible,
              bd.maintenance_status, bd.maintenance_notes, bd.notes,
              bd.room_id, r.room_number, r.room_type,
              f.id AS floor_id, f.number AS floor_number,
              b.id AS building_id, b.code AS building_code, b.name AS building_name,
              a.id AS allocation_id, a.allocated_at, a.status AS allocation_status,
              s.id AS student_db_id, s.student_id AS student_code, s.full_name AS student_name
       ${base}
       ${whereClause}
       ORDER BY b.code ASC, f.number ASC, r.room_number ASC, bd.bed_number ASC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);
    return {
      items: rows.map((b) => this.mapBedRow(b)),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  private mapBedRow(b: Record<string, unknown>) {
    return {
      id: String(b['id']),
      bedNumber: String(b['bed_number']),
      status: String(b['status']),
      bedType: String(b['bed_type'] ?? 'STANDARD'),
      isAccessible: b['is_accessible'] === true,
      maintenanceStatus: String(b['maintenance_status'] ?? 'NONE'),
      maintenanceNotes: b['maintenance_notes']
        ? String(b['maintenance_notes'])
        : null,
      notes: b['notes'] ? String(b['notes']) : null,
      roomId: String(b['room_id']),
      roomNumber: String(b['room_number']),
      roomType: String(b['room_type'] ?? ''),
      floorId: String(b['floor_id']),
      floorNumber: Number(b['floor_number']),
      buildingId: String(b['building_id']),
      buildingCode: String(b['building_code'] ?? ''),
      buildingName: String(b['building_name'] ?? ''),
      allocationId: b['allocation_id'] ? String(b['allocation_id']) : null,
      allocatedAt: b['allocated_at'] ? String(b['allocated_at']) : null,
      allocationStatus: b['allocation_status']
        ? String(b['allocation_status'])
        : null,
      studentDbId: b['student_db_id'] ? String(b['student_db_id']) : null,
      studentCode: b['student_code'] ? String(b['student_code']) : null,
      studentName: b['student_name'] ? String(b['student_name']) : null,
    };
  }

  async createBed(body: Record<string, unknown>, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    const roomId = String(body['roomId'] ?? '');
    const bedNumber = String(body['bedNumber'] ?? '').trim();
    if (!roomId || !bedNumber)
      throw new BadRequestException('roomId and bedNumber are required');
    return runInTx(async (tx) => {
      const room = await tx(
        `SELECT r.id, r.capacity, r.room_number, f.building_id
         FROM rooms r INNER JOIN floors f ON f.id = r.floor_id
         WHERE r.id = $1 FOR UPDATE OF r`,
        [roomId],
      );
      if (!room[0]) throw new NotFoundException('Room not found');
      if (!this.isGlobalAdmin(actor.role)) {
        await this.assertBuildingAccess(String(room[0]['building_id']), actor);
      }
      const existing = await tx(
        `SELECT id FROM beds WHERE room_id = $1 AND bed_number = $2`,
        [roomId, bedNumber],
      );
      if (existing[0])
        throw new ConflictException(
          `Bed ${bedNumber} already exists in this room`,
        );
      const count = await tx(
        `SELECT COUNT(*)::int AS c FROM beds WHERE room_id = $1`,
        [roomId],
      );
      if (Number(count[0]?.['c'] ?? 0) >= Number(room[0]['capacity'])) {
        throw new ConflictException(
          `Room ${room[0]['room_number']} is at capacity (${room[0]['capacity']})`,
        );
      }
      const status = String(body['status'] ?? 'AVAILABLE').toUpperCase();
      if (!BED_STATUSES.includes(status))
        throw new BadRequestException('Invalid bed status');
      if (status === 'OCCUPIED') {
        throw new BadRequestException(
          'A new bed cannot be created as OCCUPIED; allocate a student instead',
        );
      }
      const rows = await tx(
        `INSERT INTO beds (room_id, bed_number, status, bed_type, is_accessible, notes)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING id, room_id, bed_number, status, bed_type, is_accessible, notes`,
        [
          roomId,
          bedNumber,
          status,
          String(body['bedType'] ?? 'STANDARD').toUpperCase(),
          body['isAccessible'] === true || room[0]['is_accessible'] === true,
          body['notes'] ? String(body['notes']) : null,
        ],
      );
      await audit(
        tx,
        actor.userId,
        'BED_CREATE',
        'beds',
        String(rows[0]['id']),
        {
          roomId,
          bedNumber,
        },
      );
      return rows[0];
    });
  }

  async getBedDetails(bedId: string, actor: Actor) {
    const rows = await runSql(
      `SELECT bd.id, bd.bed_number, bd.status, bd.bed_type, bd.is_accessible,
              bd.maintenance_status, bd.maintenance_notes, bd.notes, bd.updated_at,
              r.id AS room_id, r.room_number, r.room_type, r.capacity,
              f.id AS floor_id, f.number AS floor_number, f.name AS floor_name,
              b.id AS building_id, b.code AS building_code, b.name AS building_name,
              b.gender AS building_gender
       FROM beds bd
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       WHERE bd.id = $1`,
      [bedId],
    );
    if (!rows[0]) throw new NotFoundException('Bed not found');
    await this.assertBuildingAccess(String(rows[0]['building_id']), actor);

    const allocationRows = await runSql(
      `SELECT a.id, a.status, a.allocated_at, a.released_at, a.source, a.notes,
              s.id AS student_db_id, s.student_id AS student_code, s.full_name, s.gender,
              s.year_of_study, d.name AS department,
              ay.name AS academic_year_name
       FROM allocations a
       INNER JOIN students s ON s.id = a.student_id
       LEFT JOIN departments d ON d.id = s.department_id
       LEFT JOIN academic_years ay ON ay.id = a.academic_year_id
       WHERE a.bed_id = $1
       ORDER BY a.allocated_at DESC`,
      [bedId],
    );
    const maintenanceRows = await runSql(
      `SELECT id, title, category, priority, status, description, technician_name,
              estimated_cost, actual_cost, repair_description, maintenance_date,
              created_at, completed_at
       FROM maintenance_requests WHERE bed_id = $1 ORDER BY created_at DESC LIMIT 20`,
      [bedId],
    );
    const active =
      allocationRows.find(
        (a) => a['status'] === 'ACTIVE' || a['status'] === 'PENDING',
      ) ?? null;
    return {
      bed: {
        id: String(rows[0]['id']),
        bedNumber: String(rows[0]['bed_number']),
        status: String(rows[0]['status']),
        bedType: String(rows[0]['bed_type'] ?? 'STANDARD'),
        isAccessible: rows[0]['is_accessible'] === true,
        maintenanceStatus: String(rows[0]['maintenance_status'] ?? 'NONE'),
        maintenanceNotes: rows[0]['maintenance_notes']
          ? String(rows[0]['maintenance_notes'])
          : null,
        notes: rows[0]['notes'] ? String(rows[0]['notes']) : null,
        roomId: String(rows[0]['room_id']),
        roomNumber: String(rows[0]['room_number']),
        roomType: String(rows[0]['room_type']),
        capacity: Number(rows[0]['capacity']),
        floorId: String(rows[0]['floor_id']),
        floorNumber: Number(rows[0]['floor_number']),
        floorName: rows[0]['floor_name'] ? String(rows[0]['floor_name']) : null,
        buildingId: String(rows[0]['building_id']),
        buildingCode: String(rows[0]['building_code']),
        buildingName: String(rows[0]['building_name']),
        buildingGender: String(rows[0]['building_gender'] ?? 'MIXED'),
        updatedAt: rows[0]['updated_at'] ? String(rows[0]['updated_at']) : null,
      },
      currentOccupant: active
        ? {
            allocationId: String(active['id']),
            allocationStatus: String(active['status']),
            allocatedAt: active['allocated_at']
              ? String(active['allocated_at'])
              : null,
            studentDbId: String(active['student_db_id']),
            studentCode: String(active['student_code']),
            fullName: String(active['full_name']),
            gender: String(active['gender']),
            yearOfStudy: Number(active['year_of_study'] ?? 1),
            department: active['department']
              ? String(active['department'])
              : null,
            academicYear: active['academic_year_name']
              ? String(active['academic_year_name'])
              : null,
          }
        : null,
      allocationHistory: allocationRows.map((a) => ({
        id: String(a['id']),
        status: String(a['status']),
        allocatedAt: a['allocated_at'] ? String(a['allocated_at']) : null,
        releasedAt: a['released_at'] ? String(a['released_at']) : null,
        source: a['source'] ? String(a['source']) : null,
        notes: a['notes'] ? String(a['notes']) : null,
        studentCode: String(a['student_code']),
        fullName: String(a['full_name']),
      })),
      maintenanceHistory: maintenanceRows,
    };
  }

  async updateBed(bedId: string, dto: UpdateBedDto, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    return runInTx(async (tx) => {
      const bed = await tx(
        `SELECT bd.id, bd.status, bd.room_id, r.capacity, r.room_number, f.building_id
         FROM beds bd INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE bd.id = $1 FOR UPDATE OF bd`,
        [bedId],
      );
      if (!bed[0]) throw new NotFoundException('Bed not found');
      if (!this.isGlobalAdmin(actor.role)) {
        await this.assertBuildingAccess(String(bed[0]['building_id']), actor);
      }
      const currentStatus = String(bed[0]['status']);
      const sets: string[] = [];
      const params: unknown[] = [];
      const push = (col: string, value: unknown) => {
        if (value === undefined) return;
        params.push(value);
        sets.push(`${col} = $${params.length}`);
      };

      if (dto.bedNumber !== undefined) {
        const bedNumber = dto.bedNumber.trim();
        if (!bedNumber)
          throw new BadRequestException('bedNumber cannot be empty');
        const clash = await tx(
          `SELECT id FROM beds WHERE room_id = $1 AND bed_number = $2 AND id <> $3`,
          [String(bed[0]['room_id']), bedNumber, bedId],
        );
        if (clash[0])
          throw new ConflictException(
            `Bed ${bedNumber} already exists in this room`,
          );
        push('bed_number', bedNumber);
      }
      push('bed_type', dto.bedType?.toUpperCase());
      push('is_accessible', dto.isAccessible);
      push('maintenance_status', dto.maintenanceStatus);
      push('maintenance_notes', dto.maintenanceNotes);
      push('notes', dto.notes);

      if (dto.status !== undefined) {
        const next = dto.status.toUpperCase();
        if (!BED_STATUSES.includes(next))
          throw new BadRequestException('Invalid bed status');
        // Guard: an occupied or reserved bed cannot be manually marked available
        // while an ACTIVE/PENDING allocation still points at it.
        if (next !== currentStatus) {
          const alloc = await tx(
            `SELECT id FROM allocations WHERE bed_id = $1 AND status IN ('ACTIVE','PENDING') LIMIT 1`,
            [bedId],
          );
          if (alloc[0] && next !== 'OCCUPIED' && next !== 'RESERVED') {
            throw new ConflictException(
              'Bed has an active/pending allocation; cancel or transfer the student first',
            );
          }
          if (next === 'MAINTENANCE' && alloc[0]) {
            throw new ConflictException(
              'Bed is occupied; transfer or cancel the allocation before marking maintenance',
            );
          }
          if (next === 'INACTIVE' && alloc[0]) {
            throw new ConflictException('Bed has an active allocation');
          }
          if (next === 'OCCUPIED' && !alloc[0]) {
            throw new ConflictException(
              'A bed becomes OCCUPIED only through a student allocation',
            );
          }
          if (next === 'RESERVED' && !alloc[0]) {
            const pending = await tx(
              `SELECT id FROM allocations WHERE bed_id = $1 AND status = 'PENDING' LIMIT 1`,
              [bedId],
            );
            if (!pending[0]) {
              throw new ConflictException(
                'A bed becomes RESERVED only through a pending allocation',
              );
            }
          }
        }
        push('status', next);
        if (next === 'MAINTENANCE') {
          push('maintenance_status', dto.maintenanceStatus ?? 'PENDING');
        }
      }
      if (sets.length === 0)
        throw new BadRequestException('No fields to update');
      sets.push('updated_at = NOW()');
      params.push(bedId);
      const updated = await tx(
        `UPDATE beds SET ${sets.join(', ')} WHERE id = $${params.length}
         RETURNING id, room_id, bed_number, status, bed_type, is_accessible, maintenance_status, notes`,
        params,
      );
      await audit(tx, actor.userId, 'BED_UPDATE', 'beds', bedId, {
        before: { status: currentStatus },
        changes: dto as unknown as Record<string, unknown>,
      });
      return updated[0];
    });
  }

  async deleteBed(bedId: string, actor: Actor) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR']);
    return runInTx(async (tx) => {
      const bed = await tx(
        `SELECT bd.id, bd.room_id, bd.bed_number, f.building_id
         FROM beds bd INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE bd.id = $1 FOR UPDATE OF bd`,
        [bedId],
      );
      if (!bed[0]) throw new NotFoundException('Bed not found');
      const alloc = await tx(
        `SELECT a.id FROM allocations a WHERE a.bed_id = $1 AND a.status IN ('ACTIVE','PENDING') LIMIT 1`,
        [bedId],
      );
      if (alloc[0])
        throw new ConflictException('Bed has an active or pending allocation');
      const historical = await tx(
        `SELECT COUNT(*)::int AS c FROM allocations WHERE bed_id = $1`,
        [bedId],
      );
      if (Number(historical[0]?.['c'] ?? 0) > 0) {
        await tx(
          `UPDATE beds SET status = 'INACTIVE', updated_at = NOW() WHERE id = $1`,
          [bedId],
        );
        await audit(tx, actor.userId, 'BED_DEACTIVATE', 'beds', bedId, {
          reason: 'Allocation history exists; archived as INACTIVE',
        });
        return { id: bedId, deleted: false, archived: true };
      }
      await tx(`DELETE FROM beds WHERE id = $1`, [bedId]);
      await audit(tx, actor.userId, 'BED_DELETE', 'beds', bedId, {
        roomId: bed[0]['room_id'],
        bedNumber: bed[0]['bed_number'],
      });
      return { id: bedId, deleted: true, archived: false };
    });
  }

  async releaseBed(bedId: string, actor: Actor, reason?: string) {
    this.assertRole(actor, ['ADMIN', 'DIRECTOR', 'SUPERVISOR']);
    return runInTx(async (tx) => {
      const bed = await tx(
        `SELECT bd.id, bd.status, f.building_id
         FROM beds bd INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE bd.id = $1 FOR UPDATE OF bd`,
        [bedId],
      );
      if (!bed[0]) throw new NotFoundException('Bed not found');
      if (!this.isGlobalAdmin(actor.role)) {
        await this.assertBuildingAccess(String(bed[0]['building_id']), actor);
      }
      const alloc = await tx(
        `SELECT a.id, a.student_id FROM allocations a
         WHERE a.bed_id = $1 AND a.status = 'ACTIVE'
         ORDER BY a.allocated_at DESC LIMIT 1 FOR UPDATE OF a`,
        [bedId],
      );
      if (!alloc[0]) {
        throw new ConflictException('Bed has no active allocation to release');
      }
      const allocationId = String(alloc[0]['id']);
      await tx(
        `UPDATE allocations
         SET status = 'CANCELLED', released_at = NOW(), cancelled_by = $2,
             cancel_reason = COALESCE($3, cancel_reason), updated_at = NOW()
         WHERE id = $1`,
        [allocationId, actor.userId, reason ?? null],
      );
      await tx(
        `UPDATE beds SET status = 'AVAILABLE', updated_at = NOW() WHERE id = $1`,
        [bedId],
      );
      await audit(
        tx,
        actor.userId,
        'ALLOCATION_CANCEL',
        'allocations',
        allocationId,
        {
          studentId: String(alloc[0]['student_id']),
          previousBedId: bedId,
          reason: reason ?? null,
          source: 'bed_release',
        },
      );
      return { bedId, allocationId, freed: true };
    });
  }

  // =========================================================================
  // VISUALIZATION (Campus → Building → Floor → Room → Bed)
  // =========================================================================

  async getBuildingStructure(buildingId: string, actor: Actor) {
    await this.assertBuildingAccess(buildingId, actor);
    const building = await runSql(
      `SELECT id, name, code, campus, building_type, gender, status, number_of_floors
       FROM buildings WHERE id = $1`,
      [buildingId],
    );
    if (!building[0]) throw new NotFoundException('Building not found');
    const floors = await runSql(
      `SELECT id, number, name, status FROM floors WHERE building_id = $1 ORDER BY number ASC`,
      [buildingId],
    );
    const rooms = await runSql(
      `SELECT r.id, r.floor_id, r.room_number, r.name, r.room_type, r.capacity,
              r.status AS stored_status, r.gender_restriction, r.is_accessible,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'RESERVED')::int AS reserved_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       LEFT JOIN beds bd ON bd.room_id = r.id
       WHERE f.building_id = $1
       GROUP BY r.id, f.number
       ORDER BY f.number ASC, r.room_number ASC`,
      [buildingId],
    );
    const beds = await runSql(
      `SELECT bd.id, bd.room_id, bd.bed_number, bd.status, bd.bed_type, bd.is_accessible,
              s.student_id AS student_code, s.full_name AS student_name
       FROM beds bd
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       LEFT JOIN allocations a ON a.bed_id = bd.id AND a.status IN ('ACTIVE','PENDING')
       LEFT JOIN students s ON s.id = a.student_id
       WHERE f.building_id = $1
       ORDER BY bd.bed_number ASC`,
      [buildingId],
    );
    const bedsByRoom = new Map<string, Record<string, unknown>[]>();
    for (const bed of beds) {
      const key = String(bed['room_id']);
      if (!bedsByRoom.has(key)) bedsByRoom.set(key, []);
      bedsByRoom.get(key)!.push({
        id: String(bed['id']),
        bedNumber: String(bed['bed_number']),
        status: String(bed['status']),
        bedType: String(bed['bed_type'] ?? 'STANDARD'),
        isAccessible: bed['is_accessible'] === true,
        studentCode: bed['student_code'] ? String(bed['student_code']) : null,
        studentName: bed['student_name'] ? String(bed['student_name']) : null,
      });
    }
    const roomsByFloor = new Map<string, Record<string, unknown>[]>();
    for (const room of rooms) {
      const key = String(room['floor_id']);
      if (!roomsByFloor.has(key)) roomsByFloor.set(key, []);
      const capability = Number(room['capacity']);
      const occupied = Number(room['occupied_beds'] ?? 0);
      roomsByFloor.get(key)!.push({
        id: String(room['id']),
        roomNumber: String(room['room_number']),
        name: room['name'] ? String(room['name']) : null,
        roomType: String(room['room_type']),
        capacity: capability,
        status: this.computeRoomStatus(room),
        genderRestriction: room['gender_restriction']
          ? String(room['gender_restriction'])
          : null,
        isAccessible: room['is_accessible'] === true,
        totalBeds: Number(room['total_beds'] ?? 0),
        occupiedBeds: occupied,
        availableBeds: Number(room['available_beds'] ?? 0),
        reservedBeds: Number(room['reserved_beds'] ?? 0),
        maintenanceBeds: Number(room['maintenance_beds'] ?? 0),
        occupancyPercentage:
          capability === 0
            ? 0
            : Number(((occupied / capability) * 100).toFixed(1)),
        beds: bedsByRoom.get(String(room['id'])) ?? [],
      });
    }
    return {
      building: {
        id: String(building[0]['id']),
        name: String(building[0]['name']),
        code: String(building[0]['code']),
        campus: building[0]['campus'] ? String(building[0]['campus']) : null,
        buildingType: String(building[0]['building_type'] ?? 'DORMITORY'),
        gender: String(building[0]['gender'] ?? 'MIXED'),
        status: String(building[0]['status'] ?? 'ACTIVE'),
        numberOfFloors:
          building[0]['number_of_floors'] == null
            ? floors.length
            : Number(building[0]['number_of_floors']),
      },
      floors: floors.map((f) => ({
        id: String(f['id']),
        number: Number(f['number']),
        name: f['name'] ? String(f['name']) : null,
        status: String(f['status'] ?? 'ACTIVE'),
        rooms: roomsByFloor.get(String(f['id'])) ?? [],
      })),
    };
  }

  async getCampusOverview(actor: Actor) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    let where = '';
    if (scope !== null) {
      if (scope.length === 0) return { campuses: [] };
      params.push(scope);
      where = `WHERE b.id = ANY($1::uuid[])`;
    }
    const buildings = await runSql(
      `SELECT b.id, b.name, b.code, COALESCE(b.campus, 'Main Campus') AS campus,
              b.status, b.gender, b.building_type,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${where}
       GROUP BY b.id
       ORDER BY campus ASC, b.code ASC`,
      params,
    );
    const campusMap = new Map<string, Record<string, unknown>[]>();
    for (const b of buildings) {
      const campus = String(b['campus']);
      if (!campusMap.has(campus)) campusMap.set(campus, []);
      campusMap.get(campus)!.push({
        id: String(b['id']),
        name: String(b['name']),
        code: String(b['code']),
        status: String(b['status'] ?? 'ACTIVE'),
        gender: String(b['gender'] ?? 'MIXED'),
        buildingType: String(b['building_type'] ?? 'DORMITORY'),
        roomCount: Number(b['room_count'] ?? 0),
        totalBeds: Number(b['total_beds'] ?? 0),
        occupiedBeds: Number(b['occupied_beds'] ?? 0),
        availableBeds: Number(b['available_beds'] ?? 0),
      });
    }
    return {
      campuses: Array.from(campusMap.entries()).map(([name, list]) => ({
        name,
        buildings: list,
      })),
    };
  }

  // =========================================================================
  // OCCUPANCY REPORTS
  // =========================================================================

  async occupancyReport(actor: Actor, buildingId?: string) {
    if (buildingId) {
      await this.assertBuildingAccess(buildingId, actor);
    }
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    const where: string[] = [];
    if (buildingId) {
      params.push(buildingId);
      where.push(`b.id = $${params.length}::uuid`);
    } else if (scope !== null) {
      if (scope.length === 0) {
        return { summary: this.emptyOccupancy(), buildings: [], rooms: [] };
      }
      params.push(scope);
      where.push(`b.id = ANY($${params.length}::uuid[])`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const buildings = await runSql(
      `SELECT b.id, b.name, b.code, b.campus, b.status, b.gender,
              COUNT(DISTINCT f.id)::int AS floor_count,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'RESERVED')::int AS reserved_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${whereClause}
       GROUP BY b.id
       ORDER BY b.code ASC`,
      params,
    );
    const rooms = await runSql(
      `SELECT r.id, r.room_number, r.room_type, r.capacity,
              f.number AS floor_number, b.code AS building_code, b.name AS building_name,
              COUNT(bd.id)::int AS total_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'RESERVED')::int AS reserved_beds,
              COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${whereClause}
       GROUP BY r.id, f.number, b.code, b.name
       ORDER BY b.code ASC, f.number ASC, r.room_number ASC`,
      params,
    );
    let totalBeds = 0;
    let occupied = 0;
    let available = 0;
    let reserved = 0;
    let maintenance = 0;
    let totalRooms = 0;
    for (const b of buildings) {
      totalBeds += Number(b['total_beds'] ?? 0);
      occupied += Number(b['occupied_beds'] ?? 0);
      available += Number(b['available_beds'] ?? 0);
      reserved += Number(b['reserved_beds'] ?? 0);
      maintenance += Number(b['maintenance_beds'] ?? 0);
      totalRooms += Number(b['room_count'] ?? 0);
    }
    return {
      summary: {
        totalBuildings: buildings.length,
        totalRooms,
        totalBeds,
        occupiedBeds: occupied,
        availableBeds: available,
        reservedBeds: reserved,
        maintenanceBeds: maintenance,
        occupancyPercentage:
          totalBeds === 0
            ? 0
            : Number(((occupied / totalBeds) * 100).toFixed(1)),
      },
      buildings: buildings.map((b) => ({
        id: String(b['id']),
        name: String(b['name']),
        code: String(b['code']),
        campus: b['campus'] ? String(b['campus']) : null,
        status: String(b['status'] ?? 'ACTIVE'),
        gender: String(b['gender'] ?? 'MIXED'),
        floorCount: Number(b['floor_count'] ?? 0),
        roomCount: Number(b['room_count'] ?? 0),
        totalBeds: Number(b['total_beds'] ?? 0),
        occupiedBeds: Number(b['occupied_beds'] ?? 0),
        availableBeds: Number(b['available_beds'] ?? 0),
        reservedBeds: Number(b['reserved_beds'] ?? 0),
        maintenanceBeds: Number(b['maintenance_beds'] ?? 0),
        occupancyPercentage:
          Number(b['total_beds'] ?? 0) === 0
            ? 0
            : Number(
                (
                  (Number(b['occupied_beds'] ?? 0) / Number(b['total_beds'])) *
                  100
                ).toFixed(1),
              ),
      })),
      rooms: rooms.map((r) => ({
        id: String(r['id']),
        roomNumber: String(r['room_number']),
        roomType: String(r['room_type']),
        capacity: Number(r['capacity']),
        floorNumber: Number(r['floor_number']),
        buildingCode: String(r['building_code']),
        buildingName: String(r['building_name']),
        totalBeds: Number(r['total_beds'] ?? 0),
        occupiedBeds: Number(r['occupied_beds'] ?? 0),
        availableBeds: Number(r['available_beds'] ?? 0),
        reservedBeds: Number(r['reserved_beds'] ?? 0),
        maintenanceBeds: Number(r['maintenance_beds'] ?? 0),
        occupancyPercentage:
          Number(r['capacity'] ?? 0) === 0
            ? 0
            : Number(
                (
                  (Number(r['occupied_beds'] ?? 0) / Number(r['capacity'])) *
                  100
                ).toFixed(1),
              ),
      })),
    };
  }

  private emptyOccupancy() {
    return {
      totalBuildings: 0,
      totalRooms: 0,
      totalBeds: 0,
      occupiedBeds: 0,
      availableBeds: 0,
      reservedBeds: 0,
      maintenanceBeds: 0,
      occupancyPercentage: 0,
    };
  }
}
