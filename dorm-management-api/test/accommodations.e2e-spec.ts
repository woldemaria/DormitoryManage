import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  closeDbClient,
  connectDbClient,
  runSql,
} from '../src/prisma/db-queries.js';
import { restoreAccommodationFixtures } from './helpers/seed-fixtures.js';

interface TestServer {
  close: () => Promise<void>;
  listen: (port: number) => Promise<void>;
  getHttpServer: () => { address: () => { port: number } };
}

let server: TestServer;
let base: string;

async function login(
  email: string,
  password: string,
): Promise<{ headers: Record<string, string> }> {
  const res = await fetch(`${base}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const body = (await res.json()) as Record<string, unknown>;
  if (!res.ok) throw new Error(`login failed: ${JSON.stringify(body)}`);
  const token = body['accessToken'] ?? body['access_token'] ?? body['token'];
  return { headers: { Authorization: `Bearer ${String(token)}` } };
}

function loginAsAdmin(): Promise<{ headers: Record<string, string> }> {
  return login(
    process.env['SEED_ADMIN_EMAIL'] ?? 'admin@dorm.edu',
    process.env['SEED_ADMIN_PASSWORD'] ?? 'Admin@12345',
  );
}

async function json(res: Response): Promise<Record<string, unknown>> {
  const text = await res.text();
  try {
    return JSON.parse(text) as Record<string, unknown>;
  } catch {
    return { raw: text };
  }
}

async function resetDb(): Promise<void> {
  await runSql(`DELETE FROM maintenance_requests`);
  await runSql(`DELETE FROM asset_history`);
  await runSql(`DELETE FROM furniture_assets`);
  await runSql(`DELETE FROM transfer_requests`);
  await runSql(`DELETE FROM allocations`);
  await runSql(`DELETE FROM allocation_batches`);
  await runSql(`DELETE FROM students`);
  await runSql(`DELETE FROM beds`);
  await runSql(`DELETE FROM rooms`);
  await runSql(`DELETE FROM floors`);
  await runSql(`DELETE FROM buildings`);
  await runSql(`DELETE FROM supervisor_building_assignments`);
  await runSql(`DELETE FROM proctor_building_assignments`);
  await runSql(`TRUNCATE audit_logs CASCADE`);
}

async function createBuilding(
  headers: Record<string, string>,
  overrides: Record<string, unknown> = {},
): Promise<{ id: string; code: string }> {
  const res = await fetch(`${base}/accommodations/buildings`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Block A',
      code: 'BLK-A',
      campus: 'Main Campus',
      buildingType: 'DORMITORY',
      gender: 'MALE',
      numberOfFloors: 2,
      status: 'ACTIVE',
      ...overrides,
    }),
  });
  const body = await json(res);
  expect(res.status, JSON.stringify(body)).toBe(201);
  return { id: String(body['id']), code: String(body['code']) };
}

async function createFloor(
  headers: Record<string, string>,
  buildingId: string,
  number = 1,
): Promise<string> {
  const res = await fetch(`${base}/accommodations/floors`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({ buildingId, number, name: `Floor ${number}` }),
  });
  const body = await json(res);
  expect(res.status, JSON.stringify(body)).toBe(201);
  return String(body['id']);
}

async function createRoom(
  headers: Record<string, string>,
  floorId: string,
  roomNumber = '101',
  capacity = 4,
): Promise<string> {
  const res = await fetch(`${base}/accommodations/rooms`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      floorId,
      roomNumber,
      roomType: 'FOUR_BED_ROOM',
      capacity,
    }),
  });
  const body = await json(res);
  expect(res.status, JSON.stringify(body)).toBe(201);
  return String(body['id']);
}

describe('accommodation management', () => {
  beforeAll(async () => {
    process.env['DATABASE_URL'] = process.env['DATABASE_URL'] ?? '';
    await connectDbClient();
    const { AppModule } = await import('../src/app.module.js');
    const { NestFactory } = await import('@nestjs/core');
    const app = await NestFactory.create(AppModule, { bodyParser: true });
    await app.listen(0);
    server = app as unknown as TestServer;
    base = `http://127.0.0.1:${server.getHttpServer().address().port}`;
  });

  afterAll(async () => {
    // Restore the seeded accommodation estate that other suites rely on.
    await restoreAccommodationFixtures();
    await server?.close();
    await closeDbClient();
  });

  beforeEach(async () => {
    await resetDb();
  });

  // -------------------------------------------------------------------------
  // Buildings
  // -------------------------------------------------------------------------

  it('creates a building with full attributes and returns stats', async () => {
    const { headers } = await loginAsAdmin();
    const res = await fetch(`${base}/accommodations/buildings`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: 'Woldia Block A',
        code: 'BLK-A',
        campus: 'Main Campus',
        buildingType: 'DORMITORY',
        gender: 'MALE',
        numberOfFloors: 3,
        description: 'Main male block',
        status: 'ACTIVE',
      }),
    });
    const body = await json(res);
    expect(res.status).toBe(201);
    expect(body['name']).toBe('Woldia Block A');
    expect(body['campus']).toBe('Main Campus');
    expect(body['status']).toBe('ACTIVE');
    expect(body['numberOfFloors']).toBe(3);
    expect(body['totalBeds']).toBe(0);

    // Duplicate code rejected with 409.
    const dup = await fetch(`${base}/accommodations/buildings`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Duplicate', code: 'BLK-A' }),
    });
    expect(dup.status).toBe(409);
  });

  it('updates a building, searches and filters the list', async () => {
    const { headers } = await loginAsAdmin();
    const a = await createBuilding(headers, { name: 'Alpha', code: 'ALPHA' });
    await createBuilding(headers, {
      name: 'Beta',
      code: 'BETA',
      campus: 'East Campus',
      status: 'MAINTENANCE',
    });

    const update = await fetch(`${base}/accommodations/buildings/${a.id}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Alpha Renamed', status: 'INACTIVE' }),
    });
    expect(update.status).toBe(200);
    const updated = await json(update);
    expect(updated['name']).toBe('Alpha Renamed');
    expect(updated['status']).toBe('INACTIVE');

    const search = await fetch(
      `${base}/accommodations/buildings?search=renamed`,
      { headers },
    );
    const searchBody = await json(search);
    expect(searchBody['total']).toBe(1);

    const statusFilter = await fetch(
      `${base}/accommodations/buildings?status=MAINTENANCE`,
      { headers },
    );
    const statusBody = await json(statusFilter);
    expect(statusBody['total']).toBe(1);

    const campusFilter = await fetch(
      `${base}/accommodations/buildings?campus=East`,
      { headers },
    );
    const campusBody = await json(campusFilter);
    expect(campusBody['total']).toBe(1);
  });

  it('blocks deleting a building that still has rooms and allows it when empty', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId);

    const blocked = await fetch(`${base}/accommodations/buildings/${b.id}`, {
      method: 'DELETE',
      headers,
    });
    expect(blocked.status).toBe(409);

    // Remove room, floor then building.
    await fetch(`${base}/accommodations/beds?roomId=${roomId}`);
    const gen = await fetch(
      `${base}/accommodations/rooms/${roomId}/generate-beds`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ count: 2 }),
      },
    );
    expect(gen.status).toBe(201);

    const delRoom = await fetch(`${base}/accommodations/rooms/${roomId}`, {
      method: 'DELETE',
      headers,
    });
    expect(delRoom.status).toBe(409); // has beds

    // Delete the beds first.
    const bedsList = await json(
      await fetch(`${base}/accommodations/beds?roomId=${roomId}`, { headers }),
    );
    const beds = bedsList['items'] as Array<Record<string, unknown>>;
    for (const bed of beds) {
      const r = await fetch(`${base}/accommodations/beds/${bed['id']}`, {
        method: 'DELETE',
        headers,
      });
      expect(r.status).toBe(200);
    }
    const delRoom2 = await fetch(`${base}/accommodations/rooms/${roomId}`, {
      method: 'DELETE',
      headers,
    });
    expect(delRoom2.status).toBe(200);
    const delFloor = await fetch(`${base}/accommodations/floors/${floorId}`, {
      method: 'DELETE',
      headers,
    });
    expect(delFloor.status).toBe(200);
    const delBuilding = await fetch(
      `${base}/accommodations/buildings/${b.id}`,
      {
        method: 'DELETE',
        headers,
      },
    );
    expect(delBuilding.status).toBe(200);
    const after = await fetch(`${base}/accommodations/buildings/${b.id}`, {
      headers,
    });
    expect(after.status).toBe(404);
  });

  it('assigns a supervisor and exposes building stats + structure', async () => {
    const { headers } = await loginAsAdmin();
    const admin = await runSql(
      `SELECT id FROM users WHERE email = 'admin@dorm.edu' LIMIT 1`,
    );
    const adminId = String(admin[0]['id']);
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id, 1);
    const roomId = await createRoom(headers, floorId, '101', 2);
    await fetch(`${base}/accommodations/rooms/${roomId}/generate-beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ count: 2 }),
    });

    const assign = await fetch(
      `${base}/accommodations/buildings/${b.id}/supervisor`,
      {
        method: 'PUT',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ supervisorId: adminId }),
      },
    );
    expect(assign.status).toBe(200);

    const stats = await json(
      await fetch(`${base}/accommodations/buildings/stats`, { headers }),
    );
    expect(stats['totalBuildings']).toBe(1);
    expect(stats['totalRooms']).toBe(1);
    expect(stats['totalBeds']).toBe(2);
    expect(stats['availableBeds']).toBe(2);

    const structure = await json(
      await fetch(`${base}/accommodations/buildings/${b.id}/structure`, {
        headers,
      }),
    );
    const floors = structure['floors'] as Array<Record<string, unknown>>;
    expect(floors).toHaveLength(1);
    const rooms = floors[0]['rooms'] as Array<Record<string, unknown>>;
    expect(rooms).toHaveLength(1);
    expect(rooms[0]['beds'] as Array<unknown>).toHaveLength(2);
  });

  // -------------------------------------------------------------------------
  // Floors & Rooms
  // -------------------------------------------------------------------------

  it('creates floors and rooms, rejects duplicate room numbers and invalid capacity', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const f1 = await createFloor(headers, b.id, 1);
    const f2 = await createFloor(headers, b.id, 2);
    expect(f1).not.toBe(f2);

    const dupFloor = await fetch(`${base}/accommodations/floors`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ buildingId: b.id, number: 1 }),
    });
    expect(dupFloor.status).toBe(409);

    const room = await createRoom(headers, f1, '101', 4);
    expect(room).toBeTruthy();
    const dupRoom = await fetch(`${base}/accommodations/rooms`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ floorId: f1, roomNumber: '101', capacity: 4 }),
    });
    expect(dupRoom.status).toBe(409);

    const badRoom = await fetch(`${base}/accommodations/rooms`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ floorId: f1, roomNumber: '102', capacity: 0 }),
    });
    expect(badRoom.status).toBe(400);
  });

  it('filters rooms by building, floor, capacity, status and search', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const f1 = await createFloor(headers, b.id, 1);
    const f2 = await createFloor(headers, b.id, 2);
    await createRoom(headers, f1, '101', 2);
    await createRoom(headers, f1, '102', 4);
    await createRoom(headers, f2, '201', 6);

    const byBuilding = await json(
      await fetch(`${base}/accommodations/rooms?buildingId=${b.id}`, {
        headers,
      }),
    );
    expect(byBuilding['total']).toBe(3);

    const byFloor = await json(
      await fetch(`${base}/accommodations/rooms?floorId=${f2}`, { headers }),
    );
    expect(byFloor['total']).toBe(1);

    const byCapacity = await json(
      await fetch(`${base}/accommodations/rooms?minCapacity=4&maxCapacity=4`, {
        headers,
      }),
    );
    expect(byCapacity['total']).toBe(1);

    const search = await json(
      await fetch(`${base}/accommodations/rooms?search=102`, { headers }),
    );
    expect(search['total']).toBe(1);

    const available = await json(
      await fetch(`${base}/accommodations/rooms?status=AVAILABLE`, { headers }),
    );
    expect(available['total']).toBe(3);
  });

  it('generates beds up to capacity and rejects overflow', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 3);

    const gen = await fetch(
      `${base}/accommodations/rooms/${roomId}/generate-beds`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ count: 3 }),
      },
    );
    expect(gen.status).toBe(201);
    const genBody = await json(gen);
    expect(genBody['created']).toBe(3);

    const again = await fetch(
      `${base}/accommodations/rooms/${roomId}/generate-beds`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ count: 1 }),
      },
    );
    expect(again.status).toBe(409);

    // Room now reports FULL.
    const detail = await json(
      await fetch(`${base}/accommodations/rooms/${roomId}`, { headers }),
    );
    const room = detail['room'] as Record<string, unknown>;
    expect(room['totalBeds']).toBe(3);
    expect(room['availableBeds']).toBe(3);
  });

  // -------------------------------------------------------------------------
  // Beds
  // -------------------------------------------------------------------------

  it('manages bed status transitions and rejects invalid ones', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 2);
    await fetch(`${base}/accommodations/rooms/${roomId}/generate-beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ count: 2 }),
    });
    const beds = (
      await json(
        await fetch(`${base}/accommodations/beds?roomId=${roomId}`, {
          headers,
        }),
      )
    )['items'] as Array<Record<string, unknown>>;
    const bedId = String(beds[0]['id']);

    // Mark maintenance.
    const maint = await fetch(`${base}/accommodations/beds/${bedId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        status: 'MAINTENANCE',
        maintenanceNotes: 'Broken frame',
      }),
    });
    expect(maint.status).toBe(200);
    const maintBody = await json(maint);
    expect(maintBody['status']).toBe('MAINTENANCE');

    // Cannot mark a vacant bed OCCUPIED manually.
    const occupied = await fetch(`${base}/accommodations/beds/${bedId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'OCCUPIED' }),
    });
    expect(occupied.status).toBe(409);

    // Back to available works.
    const avail = await fetch(`${base}/accommodations/beds/${bedId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'AVAILABLE' }),
    });
    expect(avail.status).toBe(200);
  });

  it('rejects creating a bed beyond room capacity and duplicate bed numbers', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 1);

    const created = await fetch(`${base}/accommodations/beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ roomId, bedNumber: '1' }),
    });
    expect(created.status).toBe(201);

    const dup = await fetch(`${base}/accommodations/beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ roomId, bedNumber: '1' }),
    });
    expect(dup.status).toBe(409);

    const over = await fetch(`${base}/accommodations/beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ roomId, bedNumber: '2' }),
    });
    expect(over.status).toBe(409);
  });

  it('reserves a bed for a pending allocation and releases it', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 2);
    await fetch(`${base}/accommodations/rooms/${roomId}/generate-beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ count: 2 }),
    });
    const beds = (
      await json(
        await fetch(`${base}/accommodations/beds?roomId=${roomId}`, {
          headers,
        }),
      )
    )['items'] as Array<Record<string, unknown>>;
    const bedId = String(beds[0]['id']);

    // Register a student.
    const dept = await runSql(
      `SELECT id FROM departments ORDER BY code LIMIT 1`,
    );
    const year = await runSql(
      `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
    );
    const student = await runSql(
      `INSERT INTO students (student_id, full_name, department_id, academic_year_id,
                             year_of_study, gender, eligible_for_allocation)
       VALUES ('STU-ACC1','Acc Student',$1,$2,1,'MALE',TRUE) RETURNING id`,
      [String(dept[0]['id']), String(year[0]['id'])],
    );
    const studentId = String(student[0]['id']);

    const alloc = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId, bedId }),
    });
    expect(alloc.status).toBe(201);

    const bedDetail = await json(
      await fetch(`${base}/accommodations/beds/${bedId}`, { headers }),
    );
    const bed = bedDetail['bed'] as Record<string, unknown>;
    expect(bed['status']).toBe('OCCUPIED');
    expect(bedDetail['currentOccupant']).toBeTruthy();

    // Cannot mark an occupied bed as maintenance.
    const maint = await fetch(`${base}/accommodations/beds/${bedId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'MAINTENANCE' }),
    });
    expect(maint.status).toBe(409);

    // Release the bed -> allocation cancelled, bed available again.
    const release = await fetch(
      `${base}/accommodations/beds/${bedId}/release`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ reason: 'Student left' }),
      },
    );
    expect(release.status).toBe(201);
    const bedAfter = await json(
      await fetch(`${base}/accommodations/beds/${bedId}`, { headers }),
    );
    expect((bedAfter['bed'] as Record<string, unknown>)['status']).toBe(
      'AVAILABLE',
    );
    const history = bedAfter['allocationHistory'] as Array<
      Record<string, unknown>
    >;
    expect(history[0]['status']).toBe('CANCELLED');
  });

  // -------------------------------------------------------------------------
  // Furniture & assets
  // -------------------------------------------------------------------------

  it('registers assets, moves them between rooms and records history', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const room1 = await createRoom(headers, floorId, '101', 4);
    const room2 = await createRoom(headers, floorId, '102', 4);

    const createRes = await fetch(`${base}/accommodations/assets`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assetName: 'Study Chair',
        assetCode: 'CH-001',
        category: 'BEDROOM_FURNITURE',
        assetType: 'CHAIR',
        roomId: room1,
        quantity: 4,
        condition: 'GOOD',
        purchaseDate: '2024-01-15',
        purchasePrice: 450.5,
        supplier: 'Woldia Furniture',
        warrantyInformation: '2 years',
      }),
    });
    const created = await json(createRes);
    expect(createRes.status, JSON.stringify(created)).toBe(201);
    const assetId = String(created['id']);
    expect(created['quantity']).toBe(4);
    expect(created['condition']).toBe('GOOD');

    // Duplicate asset code rejected.
    const dup = await fetch(`${base}/accommodations/assets`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assetName: 'Second',
        assetCode: 'CH-001',
        category: 'BEDROOM_FURNITURE',
      }),
    });
    expect(dup.status).toBe(409);

    // Move to room 2.
    const move = await fetch(`${base}/accommodations/assets/${assetId}/move`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        roomId: room2,
        notes: 'Transferred during repair',
      }),
    });
    expect(move.status).toBe(201);

    // Update condition.
    const cond = await fetch(
      `${base}/accommodations/assets/${assetId}/condition`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ condition: 'DAMAGED', notes: 'Broken leg' }),
      },
    );
    expect(cond.status).toBe(201);

    const details = await json(
      await fetch(`${base}/accommodations/assets/${assetId}`, { headers }),
    );
    const asset = details['asset'] as Record<string, unknown>;
    expect(asset['roomId']).toBe(room2);
    expect(asset['condition']).toBe('DAMAGED');
    const history = details['history'] as Array<Record<string, unknown>>;
    const actions = history.map((h) => h['action']);
    expect(actions).toContain('REGISTERED');
    expect(actions).toContain('MOVED');
    expect(actions).toContain('CONDITION_UPDATE');
    expect(history.length).toBeGreaterThanOrEqual(3);
  });

  it('filters assets, computes inventory stats and exports CSV/XLSX/PDF', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 4);

    for (const [name, code, category, condition] of [
      ['Chair', 'CHAIR-1', 'BEDROOM_FURNITURE', 'GOOD'],
      ['Ceiling Fan', 'FAN-1', 'ELECTRICAL_EQUIPMENT', 'DAMAGED'],
      ['Curtain', 'CURTAIN-1', 'OTHER_FACILITIES', 'NEW'],
    ] as const) {
      const res = await fetch(`${base}/accommodations/assets`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          assetName: name,
          assetCode: code,
          category,
          roomId,
          quantity: 2,
          condition,
        }),
      });
      expect(res.status).toBe(201);
    }

    const electrical = await json(
      await fetch(
        `${base}/accommodations/assets?category=ELECTRICAL_EQUIPMENT`,
        { headers },
      ),
    );
    expect(electrical['total']).toBe(1);

    const damaged = await json(
      await fetch(`${base}/accommodations/assets?condition=DAMAGED`, {
        headers,
      }),
    );
    expect(damaged['total']).toBe(1);

    const stats = await json(
      await fetch(`${base}/accommodations/assets/stats`, { headers }),
    );
    expect(stats['totalAssets']).toBe(3);
    expect(stats['totalQuantity']).toBe(6);

    const xlsx = await fetch(`${base}/accommodations/assets/report/xlsx`, {
      headers,
    });
    expect(xlsx.status).toBe(200);
    expect(xlsx.headers.get('content-type')).toContain('spreadsheetml');

    const csv = await fetch(`${base}/accommodations/assets/report/csv`, {
      headers,
    });
    expect(csv.status).toBe(200);
    const text = await csv.text();
    expect(text).toContain('CHAIR-1');

    const pdf = await fetch(`${base}/accommodations/assets/report/pdf`, {
      headers,
    });
    expect(pdf.status).toBe(200);
    expect(pdf.headers.get('content-type')).toContain('pdf');
    const buf = Buffer.from(await pdf.arrayBuffer());
    expect(buf.subarray(0, 5).toString()).toBe('%PDF-');
  });

  // -------------------------------------------------------------------------
  // Maintenance
  // -------------------------------------------------------------------------

  it('runs the full maintenance workflow: report → assign → complete → asset restored', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 2);
    const assetRes = await json(
      await fetch(`${base}/accommodations/assets`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          assetName: 'Desk',
          assetCode: 'DESK-1',
          category: 'BEDROOM_FURNITURE',
          roomId,
          condition: 'DAMAGED',
        }),
      }),
    );
    const assetId = String(assetRes['id']);

    const report = await fetch(`${base}/maintenance`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        buildingId: b.id,
        roomId,
        assetId,
        title: 'Broken desk',
        category: 'FURNITURE',
        priority: 'HIGH',
        description: 'The desk top is cracked',
      }),
    });
    const created = await json(report);
    expect(report.status, JSON.stringify(created)).toBe(201);
    const requestId = String(created['id']);
    expect(created['status']).toBe('REPORTED');

    // Asset is now flagged UNDER_MAINTENANCE.
    const assetAfter = await json(
      await fetch(`${base}/accommodations/assets/${assetId}`, { headers }),
    );
    expect((assetAfter['asset'] as Record<string, unknown>)['condition']).toBe(
      'UNDER_MAINTENANCE',
    );

    // Assign technician.
    const assign = await fetch(`${base}/maintenance/${requestId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        status: 'ASSIGNED',
        technicianName: 'Technician T1',
        estimatedCost: 120,
      }),
    });
    expect(assign.status).toBe(200);
    const assigned = await json(assign);
    expect(assigned['status']).toBe('ASSIGNED');
    expect(assigned['technicianName']).toBe('Technician T1');

    // Start work.
    const start = await fetch(`${base}/maintenance/${requestId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'IN_PROGRESS' }),
    });
    expect(start.status).toBe(200);

    // Close/complete with cost + repair description.
    const closeRes = await fetch(`${base}/maintenance/${requestId}/close`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        repairDescription: 'Replaced desk top',
        actualCost: 95.5,
        afterImageUrl: 'https://example.com/after.jpg',
      }),
    });
    expect(closeRes.status).toBe(201);
    const closed = await json(closeRes);
    expect(closed['status']).toBe('COMPLETED');
    expect(closed['completedAt'] ?? closed['completed_at']).toBeTruthy();

    // Completed requests cannot be reopened.
    const reopen = await fetch(`${base}/maintenance/${requestId}`, {
      method: 'PATCH',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'IN_PROGRESS' }),
    });
    expect(reopen.status).toBe(409);

    // Asset condition restored to GOOD after completion.
    const finalAsset = await json(
      await fetch(`${base}/accommodations/assets/${assetId}`, { headers }),
    );
    expect((finalAsset['asset'] as Record<string, unknown>)['condition']).toBe(
      'GOOD',
    );

    // Maintenance stats reflect completion.
    const stats = await json(
      await fetch(`${base}/maintenance/stats`, { headers }),
    );
    expect((stats['byStatus'] as Record<string, number>)['COMPLETED']).toBe(1);
  });

  it('reports a bed maintenance request and flags the bed MAINTENANCE, restoring on completion', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 2);
    await fetch(`${base}/accommodations/rooms/${roomId}/generate-beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ count: 2 }),
    });
    const beds = (
      await json(
        await fetch(`${base}/accommodations/beds?roomId=${roomId}`, {
          headers,
        }),
      )
    )['items'] as Array<Record<string, unknown>>;
    const bedId = String(beds[0]['id']);

    const report = await fetch(`${base}/maintenance`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        bedId,
        title: 'Broken bed frame',
        description: 'Slats broken',
        priority: 'HIGH',
      }),
    });
    expect(report.status).toBe(201);
    const requestId = String((await json(report))['id']);

    const bedAfter = await json(
      await fetch(`${base}/accommodations/beds/${bedId}`, { headers }),
    );
    const bed = bedAfter['bed'] as Record<string, unknown>;
    expect(bed['status']).toBe('MAINTENANCE');
    expect(bed['maintenanceStatus']).toBe('PENDING');

    // Maintenance bed cannot be allocated.
    const dept = await runSql(
      `SELECT id FROM departments ORDER BY code LIMIT 1`,
    );
    const year = await runSql(
      `SELECT id FROM academic_years ORDER BY is_current DESC, start_date DESC LIMIT 1`,
    );
    const student = await runSql(
      `INSERT INTO students (student_id, full_name, department_id, academic_year_id,
                             year_of_study, gender, eligible_for_allocation)
       VALUES ('STU-MNT1','Maint Student',$1,$2,1,'MALE',TRUE) RETURNING id`,
      [String(dept[0]['id']), String(year[0]['id'])],
    );
    const alloc = await fetch(`${base}/allocations`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ studentId: String(student[0]['id']), bedId }),
    });
    expect(alloc.status).toBe(409);

    // Complete -> bed available again.
    await fetch(`${base}/maintenance/${requestId}/complete`, {
      method: 'PATCH',
      headers,
    });
    const bedRestored = await json(
      await fetch(`${base}/accommodations/beds/${bedId}`, { headers }),
    );
    expect((bedRestored['bed'] as Record<string, unknown>)['status']).toBe(
      'AVAILABLE',
    );
  });

  it('rejects a maintenance request that references nothing', async () => {
    const { headers } = await loginAsAdmin();
    const res = await fetch(`${base}/maintenance`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ title: 'No location', description: 'nothing' }),
    });
    expect(res.status).toBe(400);
  });

  // -------------------------------------------------------------------------
  // Occupancy reports + RBAC
  // -------------------------------------------------------------------------

  it('computes occupancy report across buildings and rooms', async () => {
    const { headers } = await loginAsAdmin();
    const b = await createBuilding(headers);
    const floorId = await createFloor(headers, b.id);
    const roomId = await createRoom(headers, floorId, '101', 2);
    await fetch(`${base}/accommodations/rooms/${roomId}/generate-beds`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ count: 2 }),
    });

    const report = await json(
      await fetch(`${base}/accommodations/occupancy-report`, { headers }),
    );
    const summary = report['summary'] as Record<string, unknown>;
    expect(summary['totalBuildings']).toBe(1);
    expect(summary['totalBeds']).toBe(2);
    expect(summary['occupiedBeds']).toBe(0);
    expect(summary['availableBeds']).toBe(2);

    const xlsx = await fetch(`${base}/accommodations/occupancy-report/xlsx`, {
      headers,
    });
    expect(xlsx.status).toBe(200);
  });

  it('blocks STUDENT role from building and asset management endpoints', async () => {
    const roleId = await runSql(
      `SELECT id FROM roles WHERE name = 'STUDENT' LIMIT 1`,
    );
    const bcrypt = await import('bcrypt');
    const hash = await bcrypt.hash('Student@12345', 4);
    await runSql(
      `INSERT INTO users (email, password_hash, role_id, is_active)
       VALUES ('acc-student@dorm.edu', $1, $2, TRUE)
       ON CONFLICT (email) DO NOTHING`,
      [hash, String(roleId[0]['id'])],
    );
    const { headers } = await login('acc-student@dorm.edu', 'Student@12345');
    const admin = await loginAsAdmin();

    const createB = await fetch(`${base}/accommodations/buildings`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Nope', code: 'NOPE' }),
    });
    expect([401, 403]).toContain(createB.status);

    const listB = await fetch(`${base}/accommodations/buildings`, { headers });
    expect([401, 403]).toContain(listB.status);

    const createAsset = await fetch(`${base}/accommodations/assets`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        assetName: 'X',
        assetCode: 'X1',
        category: 'BEDROOM_FURNITURE',
      }),
    });
    expect([401, 403]).toContain(createAsset.status);

    // But a student CAN report a maintenance issue.
    const b = await createBuilding(admin.headers);
    const report = await fetch(`${base}/maintenance`, {
      method: 'POST',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        buildingId: b.id,
        title: 'Leak',
        description: 'Water leak',
      }),
    });
    expect(report.status).toBe(201);
  });
});
