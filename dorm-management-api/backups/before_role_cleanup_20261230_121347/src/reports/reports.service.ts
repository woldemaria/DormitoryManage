import { Inject, Injectable } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';

export type ReportType = 'attendance' | 'clearance' | 'maintenance' | 'occupancy';
export type ReportFormat = 'pdf' | 'xlsx';

@Injectable()
export class ReportsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async overview() {
    void this.db;
    const [
      bedRows,
      studentRows,
      attendanceRows,
      leaveRows,
      maintenanceRows,
      complaintRows,
      clearanceRows,
    ] = await Promise.all([
      runSql(
        `SELECT
           COUNT(*)::int AS total_beds,
           COUNT(*) FILTER (WHERE status = 'AVAILABLE')::int AS available_beds,
           COUNT(*) FILTER (WHERE status = 'OCCUPIED')::int AS occupied_beds,
           COUNT(*) FILTER (WHERE status = 'MAINTENANCE')::int AS maintenance_beds
         FROM beds`,
      ),
      runSql(`SELECT COUNT(*)::int AS total_students FROM students`),
      runSql(
        `SELECT
           COUNT(*)::int AS total_records,
           COUNT(*) FILTER (WHERE status = 'PRESENT')::int AS present,
           COUNT(*) FILTER (WHERE status = 'ABSENT')::int AS absent,
           COUNT(*) FILTER (WHERE status = 'EXCUSED')::int AS excused
         FROM attendance_records`,
      ),
      runSql(
        `SELECT
           COUNT(*)::int AS total_leaves,
           COUNT(*) FILTER (WHERE status = 'PENDING')::int AS pending,
           COUNT(*) FILTER (WHERE status = 'APPROVED')::int AS approved
         FROM leaves`,
      ),
      runSql(
        `SELECT
           COUNT(*)::int AS total_requests,
           COUNT(*) FILTER (WHERE status = 'OPEN')::int AS open_count,
           COUNT(*) FILTER (WHERE status = 'IN_PROGRESS')::int AS in_progress,
           COUNT(*) FILTER (WHERE status = 'COMPLETED')::int AS completed
         FROM maintenance_requests`,
      ),
      runSql(
        `SELECT
           COUNT(*)::int AS total_complaints,
           COUNT(*) FILTER (WHERE status = 'OPEN')::int AS open_count,
           COUNT(*) FILTER (WHERE status = 'RESOLVED')::int AS resolved_count
         FROM complaints`,
      ),
      runSql(
        `SELECT
           COUNT(*)::int AS total_clearances,
           COUNT(*) FILTER (WHERE status = 'PENDING_INSPECTION')::int AS pending_inspection,
           COUNT(*) FILTER (WHERE status = 'APPROVED')::int AS approved_count
         FROM clearances`,
      ),
    ]);

    return {
      occupancy: bedRows[0] ?? {},
      students: studentRows[0] ?? {},
      attendance: attendanceRows[0] ?? {},
      leaves: leaveRows[0] ?? {},
      maintenance: maintenanceRows[0] ?? {},
      complaints: complaintRows[0] ?? {},
      clearance: clearanceRows[0] ?? {},
      generatedAt: new Date().toISOString(),
    };
  }

  async exportReport(type: ReportType, format: ReportFormat) {
    let rows: Record<string, unknown>[] = [];

    if (type === 'occupancy') {
      rows = await runSql(
        `SELECT b.code AS building_code, b.name AS building_name,
                r.room_number, bd.bed_number, bd.status
         FROM beds bd
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         INNER JOIN buildings b ON b.id = f.building_id
         ORDER BY b.code, r.room_number, bd.bed_number`,
      );
    } else if (type === 'attendance') {
      rows = await runSql(
        `SELECT ar.id, s.student_id, s.full_name, ar.status,
                a_sess.session_date, a_sess.session_type
         FROM attendance_records ar
         LEFT JOIN students s ON s.id = ar.student_id
         LEFT JOIN attendance_sessions a_sess ON a_sess.id = ar.session_id
         ORDER BY a_sess.session_date DESC NULLS LAST`,
      );
    } else if (type === 'maintenance') {
      rows = await runSql(
        `SELECT id, category, priority, status, description, created_at, completed_at
         FROM maintenance_requests
         ORDER BY created_at DESC`,
      );
    } else {
      rows = await runSql(
        `SELECT c.id, s.student_id, s.full_name, c.status, c.inspection_passed, c.created_at
         FROM clearances c
         LEFT JOIN students s ON s.id = c.student_id
         ORDER BY c.created_at DESC`,
      );
    }

    return {
      type,
      format,
      rowCount: rows.length,
      generatedAt: new Date().toISOString(),
      rows,
    };
  }
}
