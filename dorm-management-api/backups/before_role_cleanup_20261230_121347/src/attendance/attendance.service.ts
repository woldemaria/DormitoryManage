import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runInTx, runSql } from '../prisma/db-queries.js';
import { CreateSessionDto } from './dto/create-session.dto.js';
import { RecordAttendanceDto } from './dto/record-attendance.dto.js';

@Injectable()
export class AttendanceService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async createSession(dto: CreateSessionDto, userId: string) {
    void this.db;

    const buildingId = dto.buildingId ?? null;
    const sessionDate =
      dto.sessionDate ?? new Date().toISOString().slice(0, 10);
    const sessionType = dto.type ?? 'NIGHT_CHECK';

    const rows = await runSql(
      `INSERT INTO attendance_sessions
         (building_id, session_date, session_type, created_by)
       VALUES ($1, $2::date, $3, $4)
       RETURNING id, building_id, session_date, session_type, created_by, created_at`,
      [buildingId, sessionDate, sessionType, userId],
    );

    return rows[0];
  }

  async record(dto: RecordAttendanceDto, userId: string) {
    const sessionRows = await runSql(
      `SELECT id FROM attendance_sessions WHERE id = $1 LIMIT 1`,
      [dto.sessionId],
    );

    if (!sessionRows[0]) {
      throw new NotFoundException('Attendance session not found');
    }

    const studentRows = await runSql(
      `SELECT id FROM students WHERE id = $1 LIMIT 1`,
      [dto.studentId],
    );

    if (!studentRows[0]) {
      throw new NotFoundException('Student not found');
    }

    const rows = await runSql(
      `INSERT INTO attendance_records
         (session_id, student_id, status, notes, recorded_by)
       VALUES ($1, $2, $3, $4, $5)
       ON CONFLICT (session_id, student_id)
       DO UPDATE SET
         status = EXCLUDED.status,
         notes = EXCLUDED.notes,
         recorded_by = EXCLUDED.recorded_by
       RETURNING id, session_id, student_id, status, notes, recorded_by, created_at`,
      [
        dto.sessionId,
        dto.studentId,
        dto.status,
        dto.notes ?? null,
        userId,
      ],
    );

    return rows[0];
  }

  async detectAbsents(sessionId: string) {
    return runInTx(async (txRun) => {
      const sessionRows = await txRun(
        `SELECT id, building_id
         FROM attendance_sessions
         WHERE id = $1
         LIMIT 1`,
        [sessionId],
      );

      const session = sessionRows[0];

      if (!session) {
        throw new NotFoundException('Attendance session not found');
      }

      const buildingId = session['building_id'] as string | null;

      const result = await txRun(
        `INSERT INTO attendance_records
           (session_id, student_id, status, notes)
         SELECT $2, a.student_id, 'ABSENT', 'Auto-detected absent'
         FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE a.status = 'ACTIVE'
           AND ($1::uuid IS NULL OR f.building_id = $1::uuid)
           AND NOT EXISTS (
             SELECT 1
             FROM attendance_records ar
             WHERE ar.session_id = $2
               AND ar.student_id = a.student_id
           )
         RETURNING id`,
        [buildingId, sessionId],
      );

      return {
        sessionId,
        markedAbsent: result.length,
      };
    });
  }


  async checkIn(
    dto: {
      studentNumber: string;
      status: 'PRESENT' | 'ABSENT' | 'LATE' | 'ON_LEAVE';
      notes?: string;
      sessionType?: 'MORNING' | 'EVENING' | 'NIGHT_CHECK';
    },
    userId: string,
  ) {
    const studentRows = await runSql(
      `SELECT id, student_id, full_name
       FROM students
       WHERE student_id = $1
       LIMIT 1`,
      [dto.studentNumber.trim()],
    );

    const student = studentRows[0];

    if (!student) {
      throw new NotFoundException(
        `Student number ${dto.studentNumber} was not found`,
      );
    }

    const sessionType = dto.sessionType ?? 'NIGHT_CHECK';

    let sessionRows = await runSql(
      `SELECT id
       FROM attendance_sessions
       WHERE session_date = CURRENT_DATE
         AND session_type = $1
         AND building_id IS NULL
       ORDER BY created_at DESC
       LIMIT 1`,
      [sessionType],
    );

    if (!sessionRows[0]) {
      sessionRows = await runSql(
        `INSERT INTO attendance_sessions
           (session_date, session_type, created_by)
         VALUES (CURRENT_DATE, $1, $2)
         RETURNING id`,
        [sessionType, userId],
      );
    }

    const record = await this.record(
      {
        sessionId: String(sessionRows[0]['id']),
        studentId: String(student['id']),
        status: dto.status,
        notes: dto.notes,
      },
      userId,
    );

    return {
      ...record,
      student_number: String(student['student_id']),
      student_name: String(student['full_name']),
    };
  }

  async report(sessionId?: string) {
    const params: unknown[] = [];
    const whereClause = sessionId ? 'WHERE ar.session_id = $1' : '';

    if (sessionId) {
      params.push(sessionId);
    }

    const summaryRows = await runSql(
      `SELECT
         COUNT(*)::int AS total_records,
         COUNT(*) FILTER (WHERE ar.status = 'PRESENT')::int AS present_count,
         COUNT(*) FILTER (WHERE ar.status = 'ABSENT')::int AS absent_count,
         COUNT(*) FILTER (WHERE ar.status IN ('ON_LEAVE', 'EXCUSED'))::int AS excused_count,
         COUNT(*) FILTER (WHERE ar.status = 'LATE')::int AS late_count
       FROM attendance_records ar
       ${whereClause}`,
      params,
    );

    const records = await runSql(
      `SELECT
         ar.id,
         ar.session_id,
         ar.student_id AS student_uuid,
         s.student_id AS student_id,
         s.full_name AS student_name,
         ar.status,
         ar.notes,
         ar.created_at AS timestamp,
         a_sess.session_date,
         a_sess.session_type
       FROM attendance_records ar
       LEFT JOIN students s ON s.id = ar.student_id
       LEFT JOIN attendance_sessions a_sess ON a_sess.id = ar.session_id
       ${whereClause}
       ORDER BY a_sess.session_date DESC NULLS LAST,
                s.full_name ASC NULLS LAST`,
      params,
    );

    const summary = summaryRows[0] ?? {};

    return {
      sessionId: sessionId ?? null,
      totalRecords: Number(summary['total_records'] ?? 0),
      present: Number(summary['present_count'] ?? 0),
      absent: Number(summary['absent_count'] ?? 0),
      excused: Number(summary['excused_count'] ?? 0),
      late: Number(summary['late_count'] ?? 0),
      records,
    };
  }

  async getMyAttendance(userId: string) {
    if (!userId) {
      return [];
    }
    return runSql(
      `SELECT
         ar.id,
         ar.session_id,
         ar.student_id,
         ar.status,
         
         ar.notes,
         ar.created_at AS recorded_at,
         s.student_id AS student_code,
         s.full_name,
         a_sess.session_date,
         a_sess.session_type,
         NULL::text
       FROM attendance_records ar
       INNER JOIN students s ON s.id = ar.student_id
       LEFT JOIN attendance_sessions a_sess ON a_sess.id = ar.session_id
       WHERE s.user_id = $1
       ORDER BY ar.created_at DESC NULLS LAST`,
      [userId],
    );
  }
}
