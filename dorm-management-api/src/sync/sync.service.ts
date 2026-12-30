import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runInTx, runSql } from '../prisma/db-queries.js';
import { AttendanceLifecycleService } from '../attendance/attendance-lifecycle.service.js';
import { resolveStudentId as resolveStudentEntity } from '../common/student.util.js';

export interface SyncActor {
  userId: string;
  role: string;
}

export type SyncOperationType =
  'ATTENDANCE_RECORD' | 'LEAVE_CREATE' | 'COMPLAINT_CREATE';

export interface SyncOperationInput {
  operationId: string;
  type: SyncOperationType;
  payload: Record<string, unknown>;
  clientCreatedAt?: string;
}

export interface SyncOperationResult {
  operationId: string;
  type: string;
  status: 'APPLIED' | 'DUPLICATE' | 'CONFLICT' | 'FAILED';
  entityId?: string | null;
  error?: string | null;
  data?: Record<string, unknown> | null;
}

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

@Injectable()
export class SyncService {
  constructor(
    @Inject(DB_CLIENT) private readonly db: unknown,
    private readonly attendance: AttendanceLifecycleService,
  ) {}

  // =========================================================================
  // PUSH — apply queued offline operations (idempotent by operationId)
  // =========================================================================

  async push(
    operations: SyncOperationInput[],
    actor: SyncActor,
    deviceId?: string | null,
  ) {
    if (!Array.isArray(operations)) {
      throw new BadRequestException('operations must be an array');
    }
    if (operations.length > 200) {
      throw new BadRequestException(
        'Too many operations in a single push (max 200)',
      );
    }
    const results: SyncOperationResult[] = [];
    for (const op of operations) {
      results.push(await this.applyOne(op, actor, deviceId ?? null));
    }
    return {
      results,
      applied: results.filter((r) => r.status === 'APPLIED').length,
      duplicates: results.filter((r) => r.status === 'DUPLICATE').length,
      conflicts: results.filter((r) => r.status === 'CONFLICT').length,
      failed: results.filter((r) => r.status === 'FAILED').length,
    };
  }

  private async applyOne(
    op: SyncOperationInput,
    actor: SyncActor,
    deviceId: string | null,
  ): Promise<SyncOperationResult> {
    if (!op || !op.type) {
      return {
        operationId: String(op?.operationId ?? ''),
        type: String(op?.type ?? ''),
        status: 'FAILED',
        error: 'Invalid operation',
      };
    }
    if (!UUID_PATTERN.test(String(op.operationId ?? ''))) {
      return {
        operationId: String(op.operationId ?? ''),
        type: op.type,
        status: 'FAILED',
        error: 'operationId must be a UUID',
      };
    }

    // Idempotency: if this operationId was already processed by this user,
    // return the stored result without re-applying it.
    const prior = await runSql(
      `SELECT user_id, status, result, error_message FROM sync_operations
       WHERE operation_id = $1::uuid LIMIT 1`,
      [op.operationId],
    );
    if (prior[0]) {
      if (String(prior[0]['user_id']) !== actor.userId) {
        return {
          operationId: op.operationId,
          type: op.type,
          status: 'CONFLICT',
          error: 'Operation ID belongs to a different user',
        };
      }
      if (String(prior[0]['status']) === 'APPLIED') {
        const data = this.jsonOrNull(prior[0]['result']);
        return {
          operationId: op.operationId,
          type: op.type,
          status: 'DUPLICATE',
          entityId: data?.['id'] ? String(data['id']) : null,
          data,
        };
      }
      // Previously FAILED / CONFLICT: allow a retry to attempt again.
    }

    let outcome: {
      status: SyncOperationResult['status'];
      entityId?: string | null;
      data?: Record<string, unknown> | null;
      error?: string | null;
    };
    try {
      switch (op.type) {
        case 'ATTENDANCE_RECORD':
          outcome = await this.applyAttendance(op, actor, deviceId);
          break;
        case 'LEAVE_CREATE':
          outcome = await this.applyLeave(op, actor, deviceId);
          break;
        case 'COMPLAINT_CREATE':
          outcome = await this.applyComplaint(op, actor, deviceId);
          break;
        default:
          outcome = {
            status: 'FAILED',
            error: `Unsupported operation type '${op.type}'`,
          };
      }
    } catch (e) {
      const message = e instanceof Error ? e.message : String(e);
      const conflict =
        e instanceof ConflictException ||
        /conflict|closed|already/i.test(message);
      outcome = {
        status: conflict ? 'CONFLICT' : 'FAILED',
        error: message,
      };
    }

    // Record the operation outcome in the ledger (upsert for retries).
    await runSql(
      `INSERT INTO sync_operations
         (operation_id, user_id, device_id, operation_type, payload, status,
          result, error_message, client_created_at, processed_at)
       VALUES ($1::uuid, $2::uuid, $3, $4, $5::jsonb, $6, $7::jsonb, $8, $9, NOW())
       ON CONFLICT (operation_id) DO UPDATE
         SET status = EXCLUDED.status,
             result = EXCLUDED.result,
             error_message = EXCLUDED.error_message,
             processed_at = NOW(),
             device_id = COALESCE(EXCLUDED.device_id, sync_operations.device_id)`,
      [
        op.operationId,
        actor.userId,
        deviceId,
        op.type,
        JSON.stringify(op.payload ?? {}),
        outcome.status === 'APPLIED' ? 'APPLIED' : outcome.status,
        outcome.data ? JSON.stringify(outcome.data) : null,
        outcome.error ?? null,
        op.clientCreatedAt ?? null,
      ],
    );

    return {
      operationId: op.operationId,
      type: op.type,
      status: outcome.status,
      entityId: outcome.entityId ?? null,
      data: outcome.data ?? null,
      error: outcome.error ?? null,
    };
  }

  private async applyAttendance(
    op: SyncOperationInput,
    actor: SyncActor,
    deviceId: string | null,
  ): Promise<{
    status: SyncOperationResult['status'];
    entityId?: string | null;
    data?: Record<string, unknown> | null;
  }> {
    const payload = op.payload ?? {};
    const sessionId = String(payload['sessionId'] ?? '');
    const studentId = String(
      payload['studentId'] ?? payload['studentNumber'] ?? '',
    );
    const status = String(payload['status'] ?? '').toUpperCase();
    if (!UUID_PATTERN.test(sessionId)) {
      throw new BadRequestException('sessionId must be a UUID');
    }
    if (!studentId) throw new BadRequestException('studentId is required');

    // Reuse the institutional attendance workflow (RBAC, building assignment,
    // OPEN-only, duplicate prevention, audit) inside its own transaction.
    let record: Record<string, unknown>;
    try {
      record = (await this.attendance.recordAttendance(
        sessionId,
        {
          studentId,
          status: status as 'PRESENT',
          remarks: payload['remarks'] ? String(payload['remarks']) : undefined,
          verified: payload['verified'] === true,
        },
        actor,
      )) as Record<string, unknown>;
    } catch (e) {
      // A duplicate in sync replay is NOT a failure — the record already exists
      // with the same data. Return DUPLICATE so the client marks it synced.
      const message = e instanceof Error ? e.message : String(e);
      if (/already recorded as/i.test(message)) {
        const existing = await runSql(
          `SELECT ar.id, ar.status FROM attendance_records ar
           INNER JOIN students s ON s.id = ar.student_id
           WHERE ar.session_id = $1::uuid
             AND (LOWER(s.student_id) = LOWER($2) OR s.id::text = $2)
           LIMIT 1`,
          [sessionId, studentId],
        );
        return {
          status: 'DUPLICATE',
          entityId: existing[0] ? String(existing[0]['id']) : null,
          data: existing[0]
            ? {
                id: String(existing[0]['id']),
                status: String(existing[0]['status']),
              }
            : null,
        };
      }
      throw e;
    }

    // Stamp offline metadata on the created record.
    if (record?.['id']) {
      await runSql(
        `UPDATE attendance_records
         SET offline_created = TRUE,
             device_id = COALESCE(device_id, $2),
             client_recorded_at = COALESCE($3, client_recorded_at)
         WHERE id = $1::uuid`,
        [String(record['id']), deviceId, op.clientCreatedAt ?? null],
      );
    }
    return {
      status: 'APPLIED',
      entityId: record?.['id'] ? String(record['id']) : null,
      data: record ?? null,
    };
  }

  private async applyLeave(
    op: SyncOperationInput,
    actor: SyncActor,
    deviceId: string | null,
  ): Promise<{
    status: SyncOperationResult['status'];
    entityId?: string | null;
    data?: Record<string, unknown> | null;
  }> {
    const payload = op.payload ?? {};
    const studentId = await this.resolveActorStudent(
      payload['studentId'],
      actor,
    );
    const leaveType = String(payload['leaveType'] ?? 'PERSONAL');
    const startDate = String(payload['startDate'] ?? '');
    const endDate = String(payload['endDate'] ?? '');
    const reason = payload['reason'] ? String(payload['reason']) : null;
    if (!startDate || !endDate) {
      throw new BadRequestException('startDate and endDate are required');
    }
    const rows = await runSql(
      `INSERT INTO leaves (student_id, leave_type, start_date, end_date, reason, status,
                           device_id, offline_created)
       VALUES ($1::uuid, $2, $3::date, $4::date, $5, 'PENDING', $6, TRUE)
       RETURNING id, student_id, leave_type, start_date, end_date, reason, status, created_at`,
      [studentId, leaveType, startDate, endDate, reason, deviceId],
    );
    return {
      status: 'APPLIED',
      entityId: String(rows[0]['id']),
      data: rows[0],
    };
  }

  private async applyComplaint(
    op: SyncOperationInput,
    actor: SyncActor,
    deviceId: string | null,
  ): Promise<{
    status: SyncOperationResult['status'];
    entityId?: string | null;
    data?: Record<string, unknown> | null;
  }> {
    const payload = op.payload ?? {};
    const studentId = await this.resolveActorStudent(
      payload['studentId'],
      actor,
    );
    const category = String(payload['category'] ?? 'GENERAL');
    const subject = String(
      payload['subject'] ?? payload['title'] ?? 'Complaint',
    );
    const description = String(payload['description'] ?? '');
    if (!description.trim()) {
      throw new BadRequestException('description is required');
    }
    const rows = await runSql(
      `INSERT INTO complaints (student_id, category, subject, description, status,
                               device_id, offline_created)
       VALUES ($1::uuid, $2, $3, $4, 'OPEN', $5, TRUE)
       RETURNING id, student_id, category, subject, description, status, created_at`,
      [studentId, category, subject, description, deviceId],
    );
    return {
      status: 'APPLIED',
      entityId: String(rows[0]['id']),
      data: rows[0],
    };
  }

  /**
   * Leaves/complaints must be created for a student. Students can only create
   * records for themselves; staff may pass an explicit studentId.
   */
  private async resolveActorStudent(
    rawStudentId: unknown,
    actor: SyncActor,
  ): Promise<string> {
    if (actor.role === 'STUDENT') {
      const own = await runSql(
        `SELECT id FROM students WHERE user_id = $1::uuid LIMIT 1`,
        [actor.userId],
      );
      if (!own[0]) {
        throw new ForbiddenException(
          'No student profile linked to this account',
        );
      }
      return String(own[0]['id']);
    }
    return resolveStudentEntity(rawStudentId);
  }

  // =========================================================================
  // PULL — give the client the data it needs for offline cache
  // =========================================================================

  async pull(actor: SyncActor, since?: string | null) {
    const sinceDate =
      since && /^\d{4}-\d{2}-\d{2}/.test(since)
        ? since
        : '1970-01-01T00:00:00Z';

    const isStudent = actor.role === 'STUDENT';
    const buildingScope = await this.buildingScope(actor);

    // Profile
    const profile = await runSql(
      `SELECT u.id, u.email, r.name AS role, s.student_id, s.full_name,
              s.gender, s.year_of_study, s.department_id,
              d.name AS department
       FROM users u
       LEFT JOIN roles r ON r.id = u.role_id
       LEFT JOIN students s ON s.user_id = u.id
       LEFT JOIN departments d ON d.id = s.department_id
       WHERE u.id = $1::uuid LIMIT 1`,
      [actor.userId],
    );

    // Students
    let students: Record<string, unknown>[];
    if (isStudent) {
      students = await runSql(
        `SELECT s.id, s.student_id, s.full_name, s.gender, s.year_of_study,
                d.name AS department
         FROM students s
         LEFT JOIN departments d ON d.id = s.department_id
         WHERE s.user_id = $1::uuid`,
        [actor.userId],
      );
    } else if (buildingScope !== null) {
      if (buildingScope.length === 0) {
        students = [];
      } else {
        students = await runSql(
          `SELECT DISTINCT s.id, s.student_id, s.full_name, s.gender,
                  s.year_of_study, d.name AS department
           FROM students s
           INNER JOIN allocations a ON a.student_id = s.id AND a.status = 'ACTIVE'
           INNER JOIN beds bd ON bd.id = a.bed_id
           INNER JOIN rooms rm ON rm.id = bd.room_id
           INNER JOIN floors f ON f.id = rm.floor_id
           LEFT JOIN departments d ON d.id = s.department_id
           WHERE f.building_id = ANY($1::uuid[])`,
          [buildingScope],
        );
      }
    } else {
      students = await runSql(
        `SELECT s.id, s.student_id, s.full_name, s.gender, s.year_of_study,
                d.name AS department
         FROM students s
         LEFT JOIN departments d ON d.id = s.department_id
         LIMIT 2000`,
      );
    }

    // Buildings / floors / rooms / beds
    const bParams: unknown[] = [];
    let bWhere = '';
    if (buildingScope !== null) {
      if (buildingScope.length === 0) {
        bWhere = 'WHERE FALSE';
      } else {
        bParams.push(buildingScope);
        bWhere = 'WHERE b.id = ANY($1::uuid[])';
      }
    }
    const buildings = await runSql(
      `SELECT b.id, b.name, b.code, b.campus, b.gender, b.status
       FROM buildings b ${bWhere} ORDER BY b.code ASC`,
      bParams,
    );
    const rooms = await runSql(
      `SELECT r.id, r.room_number, r.room_type, r.capacity, r.status,
              r.gender_restriction, f.number AS floor_number,
              f.id AS floor_id, b.id AS building_id, b.code AS building_code
       FROM rooms r
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       ${bWhere}
       ORDER BY b.code ASC, f.number ASC, r.room_number ASC`,
      bParams,
    );
    const beds = await runSql(
      `SELECT bd.id, bd.bed_number, bd.status, bd.room_id,
              s.student_id AS student_code, s.full_name AS student_name
       FROM beds bd
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       INNER JOIN buildings b ON b.id = f.building_id
       LEFT JOIN allocations a ON a.bed_id = bd.id AND a.status = 'ACTIVE'
       LEFT JOIN students s ON s.id = a.student_id
       ${bWhere}
       ORDER BY b.code ASC, r.room_number ASC, bd.bed_number ASC`,
      bParams,
    );

    // Allocations
    let allocations: Record<string, unknown>[];
    if (isStudent) {
      allocations = await runSql(
        `SELECT a.id, a.status, a.allocated_at,
                s.student_id, s.full_name,
                b.code AS building_code, r.room_number, bd.bed_number
         FROM allocations a
         INNER JOIN students s ON s.id = a.student_id
         LEFT JOIN beds bd ON bd.id = a.bed_id
         LEFT JOIN rooms r ON r.id = bd.room_id
         LEFT JOIN floors f ON f.id = r.floor_id
         LEFT JOIN buildings b ON b.id = f.building_id
         WHERE s.user_id = $1::uuid
         ORDER BY a.allocated_at DESC`,
        [actor.userId],
      );
    } else if (buildingScope !== null) {
      allocations =
        buildingScope.length === 0
          ? []
          : await runSql(
              `SELECT a.id, a.status, a.allocated_at,
                    s.student_id, s.full_name,
                    b.code AS building_code, r.room_number, bd.bed_number
             FROM allocations a
             INNER JOIN students s ON s.id = a.student_id
             INNER JOIN beds bd ON bd.id = a.bed_id
             INNER JOIN rooms r ON r.id = bd.room_id
             INNER JOIN floors f ON f.id = r.floor_id
             INNER JOIN buildings b ON b.id = f.building_id
             WHERE a.status = 'ACTIVE' AND f.building_id = ANY($1::uuid[])
             ORDER BY a.allocated_at DESC`,
              [buildingScope],
            );
    } else {
      allocations = await runSql(
        `SELECT a.id, a.status, a.allocated_at,
                s.student_id, s.full_name,
                b.code AS building_code, r.room_number, bd.bed_number
         FROM allocations a
         INNER JOIN students s ON s.id = a.student_id
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         INNER JOIN buildings b ON b.id = f.building_id
         WHERE a.status = 'ACTIVE'
         ORDER BY a.allocated_at DESC LIMIT 2000`,
      );
    }

    // Attendance sessions (+ records for the sessions returned)
    const sessionParams: unknown[] = [];
    const sessionWhere: string[] = [];
    if (actor.role === 'PROCTOR' || actor.role === 'SUPERVISOR') {
      if (buildingScope !== null) {
        if (buildingScope.length === 0) {
          sessionWhere.push('FALSE');
        } else {
          sessionParams.push(buildingScope);
          sessionWhere.push(
            `ses.building_id = ANY($${sessionParams.length}::uuid[])`,
          );
        }
      }
    } else if (isStudent) {
      sessionParams.push(actor.userId);
      sessionWhere.push(`EXISTS (
        SELECT 1 FROM students st
        INNER JOIN allocations al ON al.student_id = st.id AND al.status = 'ACTIVE'
        INNER JOIN beds b2 ON b2.id = al.bed_id
        INNER JOIN rooms rr ON rr.id = b2.room_id
        INNER JOIN floors ff ON ff.id = rr.floor_id
        WHERE st.user_id = $${sessionParams.length}::uuid
          AND ff.building_id = ses.building_id
      )`);
    }
    const sessionWhereClause = sessionWhere.length
      ? `WHERE ${sessionWhere.join(' AND ')}`
      : '';
    const sessions = await runSql(
      `SELECT ses.id, ses.title, ses.attendance_type, ses.attendance_date,
              ses.start_time, ses.scheduled_close_time, ses.building_id,
              ses.expected_students, ses.status, ses.instructions,
              b.code AS building_code, b.name AS building_name
       FROM attendance_sessions ses
       LEFT JOIN buildings b ON b.id = ses.building_id
       ${sessionWhereClause}
       ORDER BY ses.attendance_date DESC, ses.created_at DESC LIMIT 200`,
      sessionParams,
    );

    // Leaves and complaints
    let leaves: Record<string, unknown>[];
    if (isStudent) {
      leaves = await runSql(
        `SELECT l.id, l.leave_type, l.start_date, l.end_date, l.reason, l.status,
                l.created_at
         FROM leaves l
         INNER JOIN students s ON s.id = l.student_id
         WHERE s.user_id = $1::uuid
         ORDER BY l.created_at DESC LIMIT 200`,
        [actor.userId],
      );
    } else {
      leaves = await runSql(
        `SELECT l.id, s.student_id, s.full_name, l.leave_type, l.start_date,
                l.end_date, l.reason, l.status, l.created_at
         FROM leaves l
         LEFT JOIN students s ON s.id = l.student_id
         ORDER BY l.created_at DESC LIMIT 200`,
      );
    }

    let complaints: Record<string, unknown>[];
    if (isStudent) {
      complaints = await runSql(
        `SELECT c.id, c.category, c.subject, c.description, c.status,
                c.resolution_notes, c.created_at
         FROM complaints c
         INNER JOIN students s ON s.id = c.student_id
         WHERE s.user_id = $1::uuid
         ORDER BY c.created_at DESC LIMIT 200`,
        [actor.userId],
      );
    } else {
      complaints = await runSql(
        `SELECT c.id, s.student_id, s.full_name, c.category, c.subject,
                c.description, c.status, c.resolution_notes, c.created_at
         FROM complaints c
         LEFT JOIN students s ON s.id = c.student_id
         ORDER BY c.created_at DESC LIMIT 200`,
      );
    }

    // Notifications for the current user
    const notifications = await runSql(
      `SELECT id, title, message, is_read, read_at, created_at
       FROM notifications
       WHERE user_id = $1::uuid
       ORDER BY created_at DESC LIMIT 200`,
      [actor.userId],
    );

    return {
      serverTime: new Date().toISOString(),
      since: sinceDate,
      role: actor.role,
      profile: profile[0] ?? null,
      students,
      buildings,
      rooms,
      beds,
      allocations,
      attendanceSessions: sessions,
      leaves,
      complaints,
      notifications,
    };
  }

  private async buildingScope(actor: SyncActor): Promise<string[] | null> {
    if (actor.role === 'ADMIN' || actor.role === 'DIRECTOR') return null;
    if (actor.role === 'PROCTOR') {
      const rows = await runSql(
        `SELECT building_id FROM proctor_building_assignments
         WHERE proctor_id = $1::uuid AND is_active = TRUE`,
        [actor.userId],
      );
      return rows.map((r) => String(r['building_id']));
    }
    if (actor.role === 'SUPERVISOR') {
      const rows = await runSql(
        `SELECT building_id FROM supervisor_building_assignments
         WHERE supervisor_id = $1::uuid AND is_active = TRUE`,
        [actor.userId],
      );
      return rows.map((r) => String(r['building_id']));
    }
    return [];
  }

  private jsonOrNull(value: unknown): Record<string, unknown> | null {
    if (!value) return null;
    if (typeof value === 'string') {
      try {
        const parsed = JSON.parse(value);
        return parsed && typeof parsed === 'object'
          ? (parsed as Record<string, unknown>)
          : null;
      } catch {
        return null;
      }
    }
    if (typeof value === 'object') return value as Record<string, unknown>;
    return null;
  }

  async operationStatus(operationIds: string[], actor: SyncActor) {
    if (!operationIds.length) return [];
    const params: unknown[] = [actor.userId];
    const placeholders = operationIds.map((id) => {
      params.push(id);
      return `$${params.length}::uuid`;
    });
    const rows = await runSql(
      `SELECT operation_id, status, result, error_message, processed_at
       FROM sync_operations
       WHERE user_id = $1::uuid AND operation_id IN (${placeholders.join(',')})`,
      params,
    );
    return rows.map((r) => ({
      operationId: String(r['operation_id']),
      status: String(r['status']),
      result: this.jsonOrNull(r['result']),
      error: r['error_message'] ? String(r['error_message']) : null,
      processedAt: r['processed_at'] ? String(r['processed_at']) : null,
    }));
  }
}
