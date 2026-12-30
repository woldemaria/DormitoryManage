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
  CreateAssetDto,
  CreateAssetCategoryDto,
  MoveAssetDto,
  UpdateAssetConditionDto,
  UpdateAssetDto,
} from './dto/accommodation.dto.js';

const CONDITIONS = [
  'NEW',
  'GOOD',
  'FAIR',
  'DAMAGED',
  'UNDER_MAINTENANCE',
  'UNUSABLE',
];
const STATUSES = ['ACTIVE', 'IN_STORAGE', 'RETIRED', 'DISPOSED'];
const CATEGORIES = [
  'BEDROOM_FURNITURE',
  'ELECTRICAL_EQUIPMENT',
  'OTHER_FACILITIES',
];

export interface Actor {
  userId: string;
  role: string;
}

@Injectable()
export class AssetsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  private isGlobalAdmin(role: string): boolean {
    return role === 'ADMIN' || role === 'DIRECTOR';
  }

  private assertManage(actor: Actor): void {
    if (!['ADMIN', 'DIRECTOR', 'SUPERVISOR'].includes(actor.role)) {
      throw new ForbiddenException('You cannot manage furniture assets');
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
  // Categories
  // -------------------------------------------------------------------------

  async listCategories() {
    const rows = await runSql(
      `SELECT c.code, c.name, c.description,
              (SELECT COUNT(*)::int FROM furniture_assets a WHERE a.category = c.code) AS asset_count
       FROM asset_categories c ORDER BY c.name ASC`,
    );
    return rows.map((r) => ({
      code: String(r['code']),
      name: String(r['name']),
      description: r['description'] ? String(r['description']) : null,
      assetCount: Number(r['asset_count'] ?? 0),
    }));
  }

  async createCategory(dto: CreateAssetCategoryDto, actor: Actor) {
    this.assertManage(actor);
    const code = dto.code.trim().toUpperCase().replace(/\s+/g, '_');
    const existing = await runSql(
      `SELECT 1 FROM asset_categories WHERE code = $1`,
      [code],
    );
    if (existing[0])
      throw new ConflictException(`Category '${code}' already exists`);
    const rows = await runSql(
      `INSERT INTO asset_categories (code, name) VALUES ($1, $2) RETURNING code, name, description`,
      [code, dto.name.trim()],
    );
    return rows[0];
  }

  // -------------------------------------------------------------------------
  // Assets CRUD
  // -------------------------------------------------------------------------

  private mapAsset(row: Record<string, unknown>) {
    return {
      id: String(row['id']),
      assetName: String(row['asset_name']),
      assetCode: String(row['asset_code']),
      category: String(row['category']),
      categoryName: row['category_name'] ? String(row['category_name']) : null,
      assetType: row['asset_type'] ? String(row['asset_type']) : null,
      buildingId: row['building_id'] ? String(row['building_id']) : null,
      buildingName: row['building_name'] ? String(row['building_name']) : null,
      buildingCode: row['building_code'] ? String(row['building_code']) : null,
      floorId: row['floor_id'] ? String(row['floor_id']) : null,
      floorNumber:
        row['floor_number'] == null ? null : Number(row['floor_number']),
      roomId: row['room_id'] ? String(row['room_id']) : null,
      roomNumber: row['room_number'] ? String(row['room_number']) : null,
      quantity: Number(row['quantity'] ?? 1),
      condition: String(row['condition'] ?? 'GOOD'),
      purchaseDate: row['purchase_date'] ? String(row['purchase_date']) : null,
      purchasePrice:
        row['purchase_price'] == null ? null : Number(row['purchase_price']),
      supplier: row['supplier'] ? String(row['supplier']) : null,
      warrantyInformation: row['warranty_information']
        ? String(row['warranty_information'])
        : null,
      description: row['description'] ? String(row['description']) : null,
      imageUrl: row['image_url'] ? String(row['image_url']) : null,
      status: String(row['status'] ?? 'ACTIVE'),
      location:
        row['room_number'] != null
          ? `${row['building_code'] ?? ''} / ${row['floor_number'] ?? ''} / ${row['room_number']}`
          : row['building_code'] != null
            ? `${row['building_code']} (unassigned room)`
            : 'Unassigned',
      createdAt: row['created_at'] ? String(row['created_at']) : null,
      updatedAt: row['updated_at'] ? String(row['updated_at']) : null,
    };
  }

  async listAssets(
    actor: Actor,
    query: {
      search?: string;
      category?: string;
      condition?: string;
      status?: string;
      buildingId?: string;
      floorId?: string;
      roomId?: string;
      assetType?: string;
      page?: number;
      limit?: number;
      sortBy?: string;
      sortOrder?: string;
    },
  ) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(200, Math.max(1, query.limit ?? 25));
    const offset = (page - 1) * limit;
    const params: unknown[] = [];
    const where: string[] = [];
    const scope = await this.scopedBuildingIds(actor);
    if (scope !== null) {
      if (scope.length === 0)
        return { items: [], total: 0, page, limit, totalPages: 0 };
      params.push(scope);
      where.push(
        `(a.building_id = ANY($${params.length}::uuid[]) OR a.building_id IS NULL)`,
      );
    }
    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      where.push(
        `(a.asset_name ILIKE $${params.length} OR a.asset_code ILIKE $${params.length} OR COALESCE(a.asset_type,'') ILIKE $${params.length} OR COALESCE(a.supplier,'') ILIKE $${params.length})`,
      );
    }
    if (query.category) {
      params.push(query.category.toUpperCase());
      where.push(`a.category = $${params.length}`);
    }
    if (query.condition) {
      params.push(query.condition.toUpperCase());
      where.push(`a.condition = $${params.length}`);
    }
    if (query.status) {
      params.push(query.status.toUpperCase());
      where.push(`a.status = $${params.length}`);
    }
    if (query.buildingId) {
      params.push(query.buildingId);
      where.push(`a.building_id = $${params.length}::uuid`);
    }
    if (query.floorId) {
      params.push(query.floorId);
      where.push(`a.floor_id = $${params.length}::uuid`);
    }
    if (query.roomId) {
      params.push(query.roomId);
      where.push(`a.room_id = $${params.length}::uuid`);
    }
    if (query.assetType) {
      params.push(query.assetType.toUpperCase());
      where.push(`UPPER(COALESCE(a.asset_type,'')) = $${params.length}`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const base = `
      FROM furniture_assets a
      LEFT JOIN asset_categories c ON c.code = a.category
      LEFT JOIN buildings b ON b.id = a.building_id
      LEFT JOIN floors f ON f.id = a.floor_id
      LEFT JOIN rooms r ON r.id = a.room_id
    `;
    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total ${base} ${whereClause}`,
      params,
    );
    const allowedSort: Record<string, string> = {
      assetName: 'a.asset_name',
      assetCode: 'a.asset_code',
      category: 'a.category',
      condition: 'a.condition',
      quantity: 'a.quantity',
      status: 'a.status',
      createdAt: 'a.created_at',
    };
    const sortCol = allowedSort[query.sortBy ?? ''] ?? 'a.asset_code';
    const sortOrder =
      query.sortOrder?.toUpperCase() === 'DESC' ? 'DESC' : 'ASC';
    const dataParams = [...params, limit, offset];
    const rows = await runSql(
      `SELECT a.*, c.name AS category_name, b.name AS building_name, b.code AS building_code,
              f.number AS floor_number, r.room_number
       ${base}
       ${whereClause}
       ORDER BY ${sortCol} ${sortOrder}
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);
    return {
      items: rows.map((r) => this.mapAsset(r)),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  async getAssetDetails(assetId: string, actor: Actor) {
    const rows = await runSql(
      `SELECT a.*, c.name AS category_name, b.name AS building_name, b.code AS building_code,
              f.number AS floor_number, r.room_number
       FROM furniture_assets a
       LEFT JOIN asset_categories c ON c.code = a.category
       LEFT JOIN buildings b ON b.id = a.building_id
       LEFT JOIN floors f ON f.id = a.floor_id
       LEFT JOIN rooms r ON r.id = a.room_id
       WHERE a.id = $1`,
      [assetId],
    );
    if (!rows[0]) throw new NotFoundException('Asset not found');
    await this.assertAssetAccess(rows[0], actor);

    const history = await runSql(
      `SELECT h.id, h.action, h.previous_condition, h.new_condition, h.notes,
              h.created_at, u.email AS performed_by_email,
              fb.code AS from_building_code, fr.room_number AS from_room_number,
              tb.code AS to_building_code, tr.room_number AS to_room_number
       FROM asset_history h
       LEFT JOIN users u ON u.id = h.performed_by
       LEFT JOIN buildings fb ON fb.id = h.from_building_id
       LEFT JOIN rooms fr ON fr.id = h.from_room_id
       LEFT JOIN buildings tb ON tb.id = h.to_building_id
       LEFT JOIN rooms tr ON tr.id = h.to_room_id
       WHERE h.asset_id = $1
       ORDER BY h.created_at DESC`,
      [assetId],
    );
    const maintenance = await runSql(
      `SELECT id, title, category, priority, status, description, technician_name,
              estimated_cost, actual_cost, repair_description, maintenance_date,
              created_at, completed_at
       FROM maintenance_requests WHERE asset_id = $1 ORDER BY created_at DESC LIMIT 20`,
      [assetId],
    );
    return {
      asset: this.mapAsset(rows[0]),
      history: history.map((h) => ({
        id: String(h['id']),
        action: String(h['action']),
        previousCondition: h['previous_condition']
          ? String(h['previous_condition'])
          : null,
        newCondition: h['new_condition'] ? String(h['new_condition']) : null,
        notes: h['notes'] ? String(h['notes']) : null,
        performedBy: h['performed_by_email']
          ? String(h['performed_by_email'])
          : null,
        createdAt: h['created_at'] ? String(h['created_at']) : null,
        fromLocation:
          h['from_building_code'] != null
            ? `${h['from_building_code']} / ${h['from_room_number'] ?? '-'}`
            : null,
        toLocation:
          h['to_building_code'] != null
            ? `${h['to_building_code']} / ${h['to_room_number'] ?? '-'}`
            : null,
      })),
      maintenanceHistory: maintenance,
    };
  }

  private async assertAssetAccess(
    row: Record<string, unknown>,
    actor: Actor,
  ): Promise<void> {
    if (this.isGlobalAdmin(actor.role)) return;
    const buildingId = row['building_id'] ? String(row['building_id']) : null;
    if (!buildingId) return;
    const scope = await this.scopedBuildingIds(actor);
    if (scope !== null && !scope.includes(buildingId)) {
      throw new ForbiddenException(
        "You are not assigned to this asset's building",
      );
    }
  }

  async createAsset(dto: CreateAssetDto, actor: Actor) {
    this.assertManage(actor);
    const type = (dto.assetType ?? '').trim().toUpperCase();
    const name = dto.assetName.trim();
    const code = dto.assetCode.trim().toUpperCase();
    const category = dto.category.toUpperCase();
    if (!CATEGORIES.includes(category)) {
      throw new BadRequestException(`Invalid category '${category}'`);
    }
    const condition = (dto.condition ?? 'GOOD').toUpperCase();
    if (!CONDITIONS.includes(condition))
      throw new BadRequestException('Invalid condition');
    const status = (dto.status ?? 'ACTIVE').toUpperCase();
    if (!STATUSES.includes(status))
      throw new BadRequestException('Invalid asset status');

    return runInTx(async (tx) => {
      const existing = await tx(
        `SELECT id FROM furniture_assets WHERE asset_code = $1`,
        [code],
      );
      if (existing[0])
        throw new ConflictException(`Asset code '${code}' already exists`);

      // Resolve location hierarchy so building/floor follow the room.
      let buildingId = dto.buildingId ?? null;
      let floorId = dto.floorId ?? null;
      let roomId = dto.roomId ?? null;
      if (roomId) {
        const room = await tx(
          `SELECT r.id, r.floor_id, f.building_id FROM rooms r
           INNER JOIN floors f ON f.id = r.floor_id WHERE r.id = $1`,
          [roomId],
        );
        if (!room[0]) throw new NotFoundException('Room not found');
        floorId = String(room[0]['floor_id']);
        buildingId = String(room[0]['building_id']);
      } else if (floorId) {
        const floor = await tx(`SELECT building_id FROM floors WHERE id = $1`, [
          floorId,
        ]);
        if (!floor[0]) throw new NotFoundException('Floor not found');
        buildingId = String(floor[0]['building_id']);
      } else if (buildingId) {
        const building = await tx(`SELECT id FROM buildings WHERE id = $1`, [
          buildingId,
        ]);
        if (!building[0]) throw new NotFoundException('Building not found');
      }

      const rows = await tx(
        `INSERT INTO furniture_assets
           (asset_name, asset_code, category, asset_type, building_id, floor_id, room_id,
            quantity, condition, purchase_date, purchase_price, supplier,
            warranty_information, description, image_url, status, created_by, updated_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$17)
         RETURNING id`,
        [
          name,
          code,
          category,
          type || null,
          buildingId,
          floorId,
          roomId,
          dto.quantity ?? 1,
          condition,
          dto.purchaseDate ? new Date(dto.purchaseDate) : null,
          dto.purchasePrice ?? null,
          dto.supplier ?? null,
          dto.warrantyInformation ?? null,
          dto.description ?? null,
          dto.imageUrl ?? null,
          status,
          actor.userId,
        ],
      );
      const id = String(rows[0]['id']);
      await tx(
        `INSERT INTO asset_history
           (asset_id, action, to_building_id, to_floor_id, to_room_id, new_condition,
            notes, performed_by)
         VALUES ($1, 'REGISTERED', $2, $3, $4, $5, $6, $7)`,
        [
          id,
          buildingId,
          floorId,
          roomId,
          condition,
          'Asset registered',
          actor.userId,
        ],
      );
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'ASSET_CREATE', 'furniture_assets', $2, $3::jsonb)`,
        [
          actor.userId,
          id,
          JSON.stringify(dto as unknown as Record<string, unknown>),
        ],
      );
      return {
        id,
        assetName: name,
        assetCode: code,
        category,
        quantity: dto.quantity ?? 1,
        condition,
        status,
      };
    });
  }

  async updateAsset(assetId: string, dto: UpdateAssetDto, actor: Actor) {
    this.assertManage(actor);
    return runInTx(async (tx) => {
      const current = await tx(
        `SELECT * FROM furniture_assets WHERE id = $1 FOR UPDATE`,
        [assetId],
      );
      if (!current[0]) throw new NotFoundException('Asset not found');
      await this.assertAssetAccess(current[0], actor);

      const sets: string[] = [];
      const params: unknown[] = [];
      const push = (col: string, val: unknown) => {
        if (val === undefined) return;
        params.push(val);
        sets.push(`${col} = $${params.length}`);
      };
      push('asset_name', dto.assetName?.trim());
      push('asset_code', dto.assetCode?.trim().toUpperCase());
      push('asset_type', dto.assetType?.trim().toUpperCase());
      push('quantity', dto.quantity);
      if (dto.condition !== undefined) {
        const nextCondition = dto.condition.toUpperCase();
        if (!CONDITIONS.includes(nextCondition))
          throw new BadRequestException('Invalid condition');
        push('condition', nextCondition);
      }
      push(
        'purchase_date',
        dto.purchaseDate ? new Date(dto.purchaseDate) : undefined,
      );
      push('purchase_price', dto.purchasePrice);
      push('supplier', dto.supplier);
      push('warranty_information', dto.warrantyInformation);
      push('description', dto.description);
      push('image_url', dto.imageUrl);
      if (dto.status !== undefined) {
        const status = dto.status.toUpperCase();
        if (!STATUSES.includes(status))
          throw new BadRequestException('Invalid asset status');
        push('status', status);
      }
      if (sets.length === 0)
        throw new BadRequestException('No fields to update');
      sets.push('updated_by = $' + (params.length + 1));
      params.push(actor.userId);
      params.push(assetId);
      await tx(
        `UPDATE furniture_assets SET ${sets.join(', ')}, updated_at = NOW()
         WHERE id = $${params.length}`,
        params,
      );
      if (
        dto.condition !== undefined &&
        dto.condition.toUpperCase() !== String(current[0]['condition'])
      ) {
        await tx(
          `INSERT INTO asset_history (asset_id, action, previous_condition, new_condition, notes, performed_by)
           VALUES ($1, 'CONDITION_UPDATE', $2, $3, $4, $5)`,
          [
            assetId,
            current[0]['condition'],
            dto.condition.toUpperCase(),
            dto.notes ?? null,
            actor.userId,
          ],
        );
      }
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'ASSET_UPDATE', 'furniture_assets', $2, $3::jsonb)`,
        [
          actor.userId,
          assetId,
          JSON.stringify(dto as unknown as Record<string, unknown>),
        ],
      );
      return { id: assetId, updated: true };
    });
  }

  async deleteAsset(assetId: string, actor: Actor) {
    this.assertManage(actor);
    return runInTx(async (tx) => {
      const current = await tx(
        `SELECT id, asset_name, asset_code FROM furniture_assets WHERE id = $1`,
        [assetId],
      );
      if (!current[0]) throw new NotFoundException('Asset not found');
      const open = await tx(
        `SELECT id FROM maintenance_requests WHERE asset_id = $1 AND status NOT IN ('COMPLETED','REJECTED') LIMIT 1`,
        [assetId],
      );
      if (open[0]) {
        throw new ConflictException('Asset has an open maintenance request');
      }
      await tx(`DELETE FROM furniture_assets WHERE id = $1`, [assetId]);
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'ASSET_DELETE', 'furniture_assets', $2, $3::jsonb)`,
        [actor.userId, assetId, JSON.stringify(current[0])],
      );
      return { id: assetId, deleted: true };
    });
  }

  async moveAsset(assetId: string, dto: MoveAssetDto, actor: Actor) {
    this.assertManage(actor);
    return runInTx(async (tx) => {
      const current = await tx(
        `SELECT * FROM furniture_assets WHERE id = $1 FOR UPDATE`,
        [assetId],
      );
      if (!current[0]) throw new NotFoundException('Asset not found');
      await this.assertAssetAccess(current[0], actor);

      let buildingId = dto.buildingId ?? null;
      let floorId = dto.floorId ?? null;
      let roomId = dto.roomId ?? null;
      if (roomId) {
        const room = await tx(
          `SELECT r.id, r.floor_id, f.building_id FROM rooms r
           INNER JOIN floors f ON f.id = r.floor_id WHERE r.id = $1`,
          [roomId],
        );
        if (!room[0]) throw new NotFoundException('Room not found');
        floorId = String(room[0]['floor_id']);
        buildingId = String(room[0]['building_id']);
      } else if (floorId) {
        const floor = await tx(`SELECT building_id FROM floors WHERE id = $1`, [
          floorId,
        ]);
        if (!floor[0]) throw new NotFoundException('Floor not found');
        buildingId = String(floor[0]['building_id']);
      } else if (buildingId) {
        const building = await tx(`SELECT id FROM buildings WHERE id = $1`, [
          buildingId,
        ]);
        if (!building[0]) throw new NotFoundException('Building not found');
      }
      await tx(
        `UPDATE furniture_assets
         SET building_id = $2, floor_id = $3, room_id = $4, updated_by = $5, updated_at = NOW()
         WHERE id = $1`,
        [assetId, buildingId, floorId, roomId, actor.userId],
      );
      await tx(
        `INSERT INTO asset_history
           (asset_id, action, from_building_id, from_floor_id, from_room_id,
            to_building_id, to_floor_id, to_room_id, notes, performed_by)
         VALUES ($1, 'MOVED', $2, $3, $4, $5, $6, $7, $8, $9)`,
        [
          assetId,
          current[0]['building_id'],
          current[0]['floor_id'],
          current[0]['room_id'],
          buildingId,
          floorId,
          roomId,
          dto.notes ?? null,
          actor.userId,
        ],
      );
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'ASSET_MOVE', 'furniture_assets', $2, $3::jsonb)`,
        [
          actor.userId,
          assetId,
          JSON.stringify({
            from: {
              buildingId: current[0]['building_id'],
              floorId: current[0]['floor_id'],
              roomId: current[0]['room_id'],
            },
            to: { buildingId, floorId, roomId },
          }),
        ],
      );
      return { id: assetId, moved: true, buildingId, floorId, roomId };
    });
  }

  async updateCondition(
    assetId: string,
    dto: UpdateAssetConditionDto,
    actor: Actor,
  ) {
    this.assertManage(actor);
    const condition = dto.condition.toUpperCase();
    if (!CONDITIONS.includes(condition))
      throw new BadRequestException('Invalid condition');
    return runInTx(async (tx) => {
      const current = await tx(
        `SELECT id, condition FROM furniture_assets WHERE id = $1 FOR UPDATE`,
        [assetId],
      );
      if (!current[0]) throw new NotFoundException('Asset not found');
      await tx(
        `UPDATE furniture_assets SET condition = $2, updated_by = $3, updated_at = NOW() WHERE id = $1`,
        [assetId, condition, actor.userId],
      );
      await tx(
        `INSERT INTO asset_history
           (asset_id, action, previous_condition, new_condition, notes, performed_by)
         VALUES ($1, 'CONDITION_UPDATE', $2, $3, $4, $5)`,
        [
          assetId,
          current[0]['condition'],
          condition,
          dto.notes ?? null,
          actor.userId,
        ],
      );
      await tx(
        `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
         VALUES ($1, 'ASSET_CONDITION_UPDATE', 'furniture_assets', $2, $3::jsonb)`,
        [
          actor.userId,
          assetId,
          JSON.stringify({ previous: current[0]['condition'], condition }),
        ],
      );
      return {
        id: assetId,
        condition,
        previous: String(current[0]['condition']),
      };
    });
  }

  // -------------------------------------------------------------------------
  // Inventory statistics + reports
  // -------------------------------------------------------------------------

  async inventoryStats(actor: Actor, buildingId?: string) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    const where: string[] = [];
    if (buildingId) {
      params.push(buildingId);
      where.push(`a.building_id = $${params.length}::uuid`);
    } else if (scope !== null) {
      if (scope.length === 0) {
        return {
          totalAssets: 0,
          totalQuantity: 0,
          byCategory: [],
          byCondition: [],
          byStatus: [],
          totalPurchaseValue: 0,
        };
      }
      params.push(scope);
      where.push(`a.building_id = ANY($${params.length}::uuid[])`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const summary = await runSql(
      `SELECT COUNT(*)::int AS total_assets,
              COALESCE(SUM(a.quantity), 0)::int AS total_quantity,
              COALESCE(SUM(a.purchase_price), 0)::numeric AS total_purchase_value
       FROM furniture_assets a ${whereClause}`,
      params,
    );
    const byCategory = await runSql(
      `SELECT a.category, c.name,
              COUNT(*)::int AS count, COALESCE(SUM(a.quantity),0)::int AS quantity
       FROM furniture_assets a
       LEFT JOIN asset_categories c ON c.code = a.category
       ${whereClause} GROUP BY a.category, c.name ORDER BY quantity DESC`,
      params,
    );
    const byCondition = await runSql(
      `SELECT a.condition, COUNT(*)::int AS count, COALESCE(SUM(a.quantity),0)::int AS quantity
       FROM furniture_assets a ${whereClause} GROUP BY a.condition ORDER BY quantity DESC`,
      params,
    );
    const byStatus = await runSql(
      `SELECT a.status, COUNT(*)::int AS count, COALESCE(SUM(a.quantity),0)::int AS quantity
       FROM furniture_assets a ${whereClause} GROUP BY a.status ORDER BY quantity DESC`,
      params,
    );
    const s = summary[0] ?? {};
    return {
      totalAssets: Number(s['total_assets'] ?? 0),
      totalQuantity: Number(s['total_quantity'] ?? 0),
      totalPurchaseValue: Number(s['total_purchase_value'] ?? 0),
      byCategory: byCategory.map((r) => ({
        category: String(r['category']),
        name: r['name'] ? String(r['name']) : String(r['category']),
        count: Number(r['count'] ?? 0),
        quantity: Number(r['quantity'] ?? 0),
      })),
      byCondition: byCondition.map((r) => ({
        condition: String(r['condition']),
        count: Number(r['count'] ?? 0),
        quantity: Number(r['quantity'] ?? 0),
      })),
      byStatus: byStatus.map((r) => ({
        status: String(r['status']),
        count: Number(r['count'] ?? 0),
        quantity: Number(r['quantity'] ?? 0),
      })),
    };
  }

  async inventoryReportRows(actor: Actor, buildingId?: string) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    const where: string[] = [];
    if (buildingId) {
      params.push(buildingId);
      where.push(`a.building_id = $${params.length}::uuid`);
    } else if (scope !== null) {
      if (scope.length === 0) return [];
      params.push(scope);
      where.push(`a.building_id = ANY($${params.length}::uuid[])`);
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    return runSql(
      `SELECT a.asset_code, a.asset_name, a.category, c.name AS category_name,
              a.asset_type, a.quantity, a.condition, a.status,
              b.code AS building_code, b.name AS building_name,
              f.number AS floor_number, r.room_number,
              a.purchase_date, a.purchase_price, a.supplier, a.warranty_information
       FROM furniture_assets a
       LEFT JOIN asset_categories c ON c.code = a.category
       LEFT JOIN buildings b ON b.id = a.building_id
       LEFT JOIN floors f ON f.id = a.floor_id
       LEFT JOIN rooms r ON r.id = a.room_id
       ${whereClause}
       ORDER BY a.asset_code ASC`,
      params,
    );
  }
}
