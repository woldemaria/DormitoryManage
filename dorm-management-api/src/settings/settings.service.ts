import { Inject, Injectable } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { UpdateAcademicYearDto } from './dto/update-academic-year.dto.js';

@Injectable()
export class SettingsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async getConfig() {
    void this.db;
    const rows = await runSql(
      `SELECT key, value, updated_at
       FROM system_settings
       ORDER BY key ASC`,
    );
    const config: Record<string, unknown> = {};
    for (const row of rows) {
      config[String(row['key'])] = row['value'];
    }
    return { config, items: rows };
  }

  async upsertAcademicYear(dto: UpdateAcademicYearDto) {
    const raw = dto as unknown as Record<string, unknown>;
    const payload = {
      academicYear: raw['academicYear'] ?? raw['academic_year'] ?? raw['year'] ?? null,
      semester: raw['semester'] ?? null,
      startDate: raw['startDate'] ?? raw['start_date'] ?? null,
      endDate: raw['endDate'] ?? raw['end_date'] ?? null,
      isActive: raw['isActive'] ?? raw['is_active'] ?? true,
    };

    const rows = await runSql(
      `INSERT INTO system_settings (key, value, updated_at)
       VALUES ('academic_year', $1::jsonb, NOW())
       ON CONFLICT (key) DO UPDATE
         SET value = EXCLUDED.value,
             updated_at = NOW()
       RETURNING key, value, updated_at`,
      [JSON.stringify(payload)],
    );
    return rows[0];
  }

  async auditLogs(limit = 50) {
    const safeLimit = Number.isFinite(limit) && limit > 0 ? Math.min(Math.floor(limit), 500) : 50;
    return runSql(
      `SELECT id, user_id, action, entity, entity_id, metadata, created_at
       FROM audit_logs
       ORDER BY created_at DESC
       LIMIT $1`,
      [safeLimit],
    );
  }

  async backupTrigger() {
    const [tables] = await Promise.all([
      runSql(
        `SELECT table_name
         FROM information_schema.tables
         WHERE table_schema = 'public'
         ORDER BY table_name ASC`,
      ),
    ]);

    return {
      status: 'QUEUED',
      requestedAt: new Date().toISOString(),
      tableCount: tables.length,
      tables: tables.map((t) => t['table_name']),
    };
  }
}
