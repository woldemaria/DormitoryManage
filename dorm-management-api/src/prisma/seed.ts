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
      'ATTENDANCE_OFFICER',
      'MAINTENANCE_STAFF',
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

    const deptRows = await runSql(
      `INSERT INTO departments (code, name)
       VALUES ('CS', 'Computer Science')
       ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name
       RETURNING id`,
    );
    const deptId = deptRows[0]?.['id'];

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

    const bRows = await runSql(
      `INSERT INTO buildings (name, code, gender)
       VALUES ('Main Dormitory', 'BLDG-A', 'MALE')
       ON CONFLICT (code) DO UPDATE SET name = EXCLUDED.name
       RETURNING id`,
    );
    const buildingId = bRows[0]?.['id'];

    if (buildingId) {
      const fRows = await runSql(
        `INSERT INTO floors (building_id, number)
         VALUES ($1, 1)
         ON CONFLICT (building_id, number) DO UPDATE SET number = EXCLUDED.number
         RETURNING id`,
        [buildingId],
      );
      const floorId = fRows[0]?.['id'];

      if (floorId) {
        const rRows = await runSql(
          `INSERT INTO rooms (floor_id, room_number, room_type, capacity)
           VALUES ($1, '101', 'SINGLE', 1)
           ON CONFLICT (floor_id, room_number) DO UPDATE SET capacity = EXCLUDED.capacity
           RETURNING id`,
          [floorId],
        );
        const roomId = rRows[0]?.['id'];

        if (roomId) {
          await runSql(
            `INSERT INTO beds (room_id, bed_number, status)
             VALUES ($1, 'BED-1', 'AVAILABLE')
             ON CONFLICT (room_id, bed_number) DO NOTHING`,
            [roomId],
          );
        }
      }
    }

    console.log('Seed completed:', { adminEmail, deptId, academicYearId });
  } finally {
    await closeDbClient();
  }
}

seed().catch((err) => {
  console.error('Seed failed:', err);
  process.exit(1);
});
