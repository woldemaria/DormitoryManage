import { runSql } from '../../src/prisma/db-queries.js';

/**
 * Recreates the base accommodation fixtures normally created by `seed.ts`.
 * Test suites that delete buildings/rooms/beds for isolation must call this
 * so other suites that rely on the seeded estate keep working.
 */
export async function restoreAccommodationFixtures(): Promise<void> {
  const buildings: Array<[string, string, string | null]> = [
    ['Main Hall', 'BLDG-A', 'MALE'],
    ['Women Hall', 'BLDG-B', 'FEMALE'],
    ['Mixed Hall', 'BLDG-C', null],
    ['Overflow', 'BLDG-D', 'MALE'],
  ];
  const roomPlans: Record<string, Array<[string, string, number]>> = {
    'BLDG-A': [
      ['101', 'DOUBLE', 2],
      ['102', 'DOUBLE', 2],
      ['201', 'SINGLE', 1],
      ['202', 'DOUBLE', 2],
    ],
    'BLDG-B': [
      ['101', 'DOUBLE', 2],
      ['102', 'SINGLE', 1],
    ],
    'BLDG-C': [
      ['301', 'DOUBLE', 2],
      ['302', 'DOUBLE', 2],
    ],
    'BLDG-D': [['401', 'DOUBLE', 2]],
  };

  for (const [name, code, gender] of buildings) {
    const existing = await runSql(
      `SELECT id FROM buildings WHERE code = $1 LIMIT 1`,
      [code],
    );
    if (existing[0]) continue;
    const bRows = await runSql(
      `INSERT INTO buildings (name, code, gender)
       VALUES ($1, $2, $3)
       ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name, gender = EXCLUDED.gender
       RETURNING id`,
      [name, code, gender],
    );
    const buildingId = bRows[0]?.['id'];
    if (!buildingId) continue;
    for (const [roomNumber, roomType, capacity] of roomPlans[code] ?? []) {
      const fRows = await runSql(
        `INSERT INTO floors (building_id, number) VALUES ($1, 1)
         ON CONFLICT (building_id, number) DO UPDATE SET number = EXCLUDED.number
         RETURNING id`,
        [buildingId],
      );
      const floorId = fRows[0]?.['id'];
      if (!floorId) continue;
      const rRows = await runSql(
        `INSERT INTO rooms (floor_id, room_number, room_type, capacity)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (floor_id, room_number) DO UPDATE SET capacity = EXCLUDED.capacity
         RETURNING id`,
        [floorId, roomNumber, roomType, capacity],
      );
      const roomId = rRows[0]?.['id'];
      if (!roomId) continue;
      for (let i = 1; i <= capacity; i++) {
        await runSql(
          `INSERT INTO beds (room_id, bed_number, status)
           VALUES ($1, $2, 'AVAILABLE')
           ON CONFLICT (room_id, bed_number) DO NOTHING`,
          [roomId, `BED-${i}`],
        );
      }
    }
  }
}
