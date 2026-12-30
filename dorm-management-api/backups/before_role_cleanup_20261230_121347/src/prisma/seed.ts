import 'dotenv/config';
import * as bcrypt from 'bcrypt';
import { closeDbClient, connectDbClient, runSql } from './db-queries.js';

async function seed() {
  await connectDbClient();

  try {
    const roles = [
      'ADMIN',
      'DIRECTOR',
      'SUPERVISOR',
      'PROCTOR',
      'ATTENDANCE_OFFICER',
      'STUDENT',
    ];
    for (const role of roles) {
      await runSql(
        `INSERT INTO roles (name) VALUES ($1) ON CONFLICT (name) DO NOTHING`,
        [role],
      );
    }

    const adminEmail = process.env['SEED_ADMIN_EMAIL'] ?? 'admin@dorm.edu';
    const adminPassword = process.env['SEED_ADMIN_PASSWORD'] ?? 'Admin@12345';
    const passwordHash = await bcrypt.hash(adminPassword, 10);

    await runSql(
      `INSERT INTO users (email, password_hash, role_id, is_active)
       SELECT $1, $2, id, TRUE FROM roles WHERE name = 'ADMIN'
       ON CONFLICT (email) DO NOTHING`,
      [adminEmail, passwordHash],
    );

    const depts = [
      ['CS', 'Computer Science'],
      ['MEE', 'Mechanical Engineering'],
      ['CHE', 'Chemical Engineering'],
    ];
    for (const [code, name] of depts) {
      await runSql(
        `INSERT INTO departments (code, name) VALUES ($1, $2)
         ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name`,
        [code, name],
      );
    }

    const existingAy = await runSql(
      `SELECT id FROM academic_years WHERE is_current = TRUE LIMIT 1`,
    );
    let academicYearId = existingAy[0]?.['id'];
    if (!academicYearId) {
      const ayRows = await runSql(
        `INSERT INTO academic_years (name, semester, is_current, start_date, end_date)
         VALUES ('2026/2027', 'Semester 1', TRUE, '2026-09-01', '2027-02-01')
         RETURNING id`,
      );
      academicYearId = ayRows[0]?.['id'];
    }

    const buildings = [
      ['Main Hall', 'BLDG-A', 'MALE'],
      ['Women Hall', 'BLDG-B', 'FEMALE'],
      ['Mixed Hall', 'BLDG-C', undefined as unknown as string],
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
      'BLDG-D': [
        ['401', 'DOUBLE', 2],
      ],
    };

    for (const [name, code, gender] of buildings) {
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

    console.log('Seed completed:', {
      adminEmail,
      academicYearId,
      buildings: buildings.map((b) => b[1]),
    });
  } finally {
    await closeDbClient();
  }
}

seed().catch((err) => {
  console.error(err);
  process.exit(1);
});