import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateBuildingDto } from './dto/create-building.dto.js';
import { CreateFloorDto } from './dto/create-floor.dto.js';
import { CreateRoomDto } from './dto/create-room.dto.js';
import { CreateBedDto } from './dto/create-bed.dto.js';

export interface UpdateBedStatusInput {
  status: string;
}

@Injectable()
export class DormitoryService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async createBuilding(dto: CreateBuildingDto) {
    void this.db;
    const rows = await runSql(
      `INSERT INTO buildings (name, code, gender)
       VALUES ($1, $2, $3)
       ON CONFLICT (code) DO UPDATE
         SET name = EXCLUDED.name,
             gender = COALESCE(EXCLUDED.gender, buildings.gender)
       RETURNING id, name, code, gender`,
      [dto.name.trim(), dto.code.trim(), dto.gender ?? null],
    );
    return rows[0];
  }

  async listBuildings(userId?: string, role?: string) {
    const proctorFilter = role === 'PROCTOR'
      ? `WHERE EXISTS (
           SELECT 1 FROM proctor_building_assignments pba
           WHERE pba.proctor_id = $1::uuid
             AND pba.building_id = b.id
             AND pba.is_active = TRUE
         )`
      : '';
    return runSql(
      `SELECT b.id, b.name, b.code, b.gender,
              COUNT(DISTINCT f.id)::int AS floor_count,
              COUNT(DISTINCT r.id)::int AS room_count,
              COUNT(bd.id)::int AS bed_count
       FROM buildings b
       LEFT JOIN floors f ON f.building_id = b.id
       LEFT JOIN rooms r ON r.floor_id = f.id
       LEFT JOIN beds bd ON bd.room_id = r.id
       ${proctorFilter}
       GROUP BY b.id, b.name, b.code, b.gender
       ORDER BY b.code ASC`,
      role === 'PROCTOR' ? [userId] : [],
    );
  }

  async findAllBuildings() {
    return this.listBuildings();
  }

  async createFloor(dto: CreateFloorDto) {
    const bRows = await runSql(`SELECT id FROM buildings WHERE id = $1 LIMIT 1`, [
      dto.buildingId,
    ]);
    if (!bRows[0]) {
      throw new NotFoundException('Building not found');
    }

    const rows = await runSql(
      `INSERT INTO floors (building_id, number)
       VALUES ($1, $2)
       ON CONFLICT (building_id, number) DO UPDATE SET number = EXCLUDED.number
       RETURNING id, building_id, number`,
      [dto.buildingId, dto.number],
    );
    return rows[0];
  }

  async listRooms(userId?: string, role?: string) {
    const proctorFilter = role === 'PROCTOR'
      ? `WHERE EXISTS (
           SELECT 1 FROM proctor_building_assignments pba
           WHERE pba.proctor_id = $1::uuid
             AND pba.building_id = b.id
             AND pba.is_active = TRUE
         )`
      : '';
    return runSql(
      `SELECT r.id, r.floor_id, r.room_number, r.room_type, r.capacity,
              f.number AS floor_number,
              b.id AS building_id, b.name AS building_name, b.code AS building_code,
              COALESCE(stats.occupied_beds, 0)::int AS occupied_beds,
              COALESCE(stats.total_beds, 0)::int AS total_beds,
              COALESCE(stats.maintenance_beds, 0)::int AS maintenance_beds,
              CASE
                WHEN COALESCE(stats.maintenance_beds, 0) > 0 THEN 'MAINTENANCE'
                WHEN COALESCE(stats.occupied_beds, 0) >= r.capacity THEN 'FULL'
                ELSE 'AVAILABLE'
              END AS status
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       LEFT JOIN (
         SELECT room_id,
                COUNT(*)::int AS total_beds,
                COUNT(*) FILTER (WHERE status = 'OCCUPIED')::int AS occupied_beds,
                COUNT(*) FILTER (WHERE status = 'MAINTENANCE')::int AS maintenance_beds
         FROM beds
         GROUP BY room_id
       ) stats ON stats.room_id = r.id
       ${proctorFilter}
       ORDER BY b.code ASC, f.number ASC, r.room_number ASC`,
      role === 'PROCTOR' ? [userId] : [],
    );
  }

  async createRoom(dto: CreateRoomDto) {
    const fRows = await runSql(`SELECT id FROM floors WHERE id = $1 LIMIT 1`, [
      dto.floorId,
    ]);
    if (!fRows[0]) {
      throw new NotFoundException('Floor not found');
    }

    const rows = await runSql(
      `INSERT INTO rooms (floor_id, room_number, room_type, capacity)
       VALUES ($1, $2, $3, $4)
       ON CONFLICT (floor_id, room_number) DO UPDATE
         SET room_type = EXCLUDED.room_type,
             capacity = EXCLUDED.capacity
       RETURNING id, floor_id, room_number, room_type, capacity`,
      [dto.floorId, dto.roomNumber.trim(), dto.roomType, dto.capacity],
    );
    return rows[0];
  }

  async createBed(dto: CreateBedDto) {
    const rRows = await runSql(`SELECT id FROM rooms WHERE id = $1 LIMIT 1`, [
      dto.roomId,
    ]);
    if (!rRows[0]) {
      throw new NotFoundException('Room not found');
    }

    const status = dto.status ?? 'AVAILABLE';
    const rows = await runSql(
      `INSERT INTO beds (room_id, bed_number, status)
       VALUES ($1, $2, $3)
       ON CONFLICT (room_id, bed_number) DO UPDATE SET status = EXCLUDED.status
       RETURNING id, room_id, bed_number, status`,
      [dto.roomId, dto.bedNumber.trim(), status],
    );
    return rows[0];
  }

  async availabilitySummary(buildingId?: string, userId?: string, role?: string) {
    const params: unknown[] = [];
    let whereClause = '';
    if (role === 'PROCTOR') {
      params.push(userId ?? null, buildingId ?? null);
      whereClause = `WHERE EXISTS (
        SELECT 1 FROM proctor_building_assignments pba
        WHERE pba.proctor_id = $1::uuid
          AND pba.building_id = b.id
          AND pba.is_active = TRUE
      ) AND ($2::uuid IS NULL OR b.id = $2::uuid)`;
    } else if (buildingId) {
      params.push(buildingId);
      whereClause = 'WHERE b.id = $1';
    }

    const summaryRows = await runSql(
      `SELECT
         COUNT(bd.id)::int AS total_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
       FROM beds bd
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       ${whereClause}`,
      params,
    );

    const beds = await runSql(
      `SELECT bd.id, bd.bed_number, bd.status,
              r.id AS room_id, r.room_number, r.room_type, r.capacity,
              f.number AS floor_number,
              b.id AS building_id, b.name AS building_name, b.code AS building_code
       FROM beds bd
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       ${whereClause}
       ORDER BY b.code ASC, f.number ASC, r.room_number ASC, bd.bed_number ASC`,
      params,
    );

    const s = summaryRows[0] ?? {};
    return {
      buildingId: buildingId ?? null,
      totalBeds: Number(s['total_beds'] ?? 0),
      availableBeds: Number(s['available_beds'] ?? 0),
      occupiedBeds: Number(s['occupied_beds'] ?? 0),
      maintenanceBeds: Number(s['maintenance_beds'] ?? 0),
      beds,
    };
  }

  async getAvailability(buildingId?: string, userId?: string, role?: string) {
    return this.availabilitySummary(buildingId, userId, role);
  }

  async updateBedStatus(bedId: string, input: string | UpdateBedStatusInput) {
    const status = typeof input === 'string' ? input : input.status;
    const rows = await runSql(
      `UPDATE beds
       SET status = $1
       WHERE id = $2
       RETURNING id, room_id, bed_number, status`,
      [status, bedId],
    );
    if (!rows[0]) {
      throw new NotFoundException('Bed not found');
    }
    return rows[0];
  }
}
