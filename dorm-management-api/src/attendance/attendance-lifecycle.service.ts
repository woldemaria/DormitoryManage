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
  CloseAttendanceSessionDto,
  CreateAttendanceSessionDto,
  MissingResolution,
  RecordAttendanceDto,
  UpdateAttendanceSessionDto,
} from './dto/attendance-lifecycle.dto.js';

export interface Actor {
  userId: string;
  role: string;
}

type Tx = (query: string, params?: unknown[]) => Promise<Record<string, unknown>[]>;

const ADMIN_ROLES = ['ADMIN', 'DIRECTOR'];
const MANAGE_ROLES = ['ADMIN', 'DIRECTOR', 'SUPERVISOR'];
const RECORD_ROLES = ['ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR', 'ATTENDANCE_OFFICER'];
const OPEN_CLOSE_ROLES = ['ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR'];
const REOPEN_ROLES = ['ADMIN', 'DIRECTOR'];

const VALID_TYPES = ['MORNING', 'EVENING', 'NIGHT', 'CUSTOM'];
const VALID_STATUSES = ['SCHEDULED', 'OPEN', 'CLOSED', 'FINALIZED', 'CANCELLED'];
const VALID_ATTENDANCE = ['PRESENT', 'ABSENT', 'LATE', 'EXCUSED'];

/** Parse "HH:MM" or "HH:MM:SS" into a normalized HH:MM string, or null. */
function normalizeTime(value?: string | null): string | null {
  if (!value) return null;
  const match = /^(\d{1,2}):(\d{2})(?::(\d{2}))?$/.exec(String(value).trim());
  if (!match) return null;
  const h = Number(match[1]);
  const m = Number(match[2]);
  if (h < 0 || h > 23 || m < 0 || m > 59) return null;
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

/** Convert a JS Date to 'YYYY-MM-DD' (UTC-safe for date-only columns). */
function toDateString(value?: string | Date | null): string | null {
  // Use LOCAL date parts: pg DATE columns come back as JS Dates at local
  // midnight, and UTC conversion would shift them to the previous day.
  if (!value) return null;
  if (value instanceof Date) {
    if (Number.isNaN(value.getTime())) return null;
    const y = value.getFullYear();
    const mo = String(value.getMonth() + 1).padStart(2, '0');
    const da = String(value.getDate()).padStart(2, '0');
    return `${y}-${mo}-${da}`;
  }
  const s = String(value).trim();
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(s);
  if (m) return `${m[1]}-${m[2]}-${m[3]}`;
  const d = new Date(s);
  if (Number.isNaN(d.getTime())) return null;
  const y = d.getFullYear();
  const mo = String(d.getMonth() + 1).padStart(2, '0');
  const da = String(d.getDate()).padStart(2, '0');
  return `${y}-${mo}-${da}`;
}

@Injectable()
export class AttendanceLifecycleService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  // =========================================================================
  // Access control
  // =========================================================================

  private isAdmin(role: string): boolean {
    return ADMIN_ROLES.includes(role);
  }

  private assertRole(actor: Actor, allowed: string[]): void {
    if (!allowed.includes(actor.role)) {
      throw new ForbiddenException('You do not have permission for this action');
    }
  }

  /** Building ids the actor may manage, or null for global admins. */
  private async scopedBuildingIds(actor: Actor): Promise<string[] | null> {
    if (this.isAdmin(actor.role)) return null;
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

  private async hasBuildingAssignment(
    run: Tx,
    actor: Actor,
    buildingId: string | null,
  ): Promise<boolean> {
    if (this.isAdmin(actor.role)) return true;
    if (!buildingId) return false;
    if (actor.role === 'PROCTOR') {
      const rows = await run(
        `SELECT 1 FROM proctor_building_assignments
         WHERE proctor_id = $1::uuid AND building_id = $2::uuid AND is_active = TRUE LIMIT 1`,
        [actor.userId, buildingId],
      );
      return Boolean(rows[0]);
    }
    if (actor.role === 'SUPERVISOR') {
      const rows = await run(
        `SELECT 1 FROM supervisor_building_assignments
         WHERE supervisor_id = $1::uuid AND building_id = $2::uuid AND is_active = TRUE LIMIT 1`,
        [actor.userId, buildingId],
      );
      return Boolean(rows[0]);
    }
    return false;
  }

  private async assertBuildingAccess(
    run: Tx,
    actor: Actor,
    buildingId: string | null,
  ): Promise<void> {
    if (this.isAdmin(actor.role)) return;
    if (!buildingId) {
      throw new ForbiddenException('This session has no assigned building');
    }
    const assigned = await this.hasBuildingAssignment(run, actor, buildingId);
    if (!assigned) {
      throw new ForbiddenException('You are not assigned to this building');
    }
  }

  /** Is the actor an attendance officer for this session or its building? */
  private async isSessionOfficer(
    run: Tx,
    actor: Actor,
    sessionId: string,
    buildingId: string | null,
  ): Promise<boolean> {
    if (this.isAdmin(actor.role)) return true;
    const officer = await run(
      `SELECT 1 FROM attendance_session_officers
       WHERE session_id = $1::uuid AND user_id = $2::uuid LIMIT 1`,
      [sessionId, actor.userId],
    );
    if (officer[0]) return true;
    // A PROCTOR/SUPERVISOR assigned to the session's building can also record.
    if (actor.role === 'PROCTOR' || actor.role === 'SUPERVISOR') {
      return this.hasBuildingAssignment(run, actor, buildingId);
    }
    // Attendance officers are building-scoped through the session officer list
    // (or supervisors who are also assigned); otherwise no access.
    return false;
  }

  // =========================================================================
  // Session CRUD / scheduling
  // =========================================================================

  async createSession(dto: CreateAttendanceSessionDto, actor: Actor) {
    this.assertRole(actor, MANAGE_ROLES);
    const date = toDateString(dto.attendanceDate);
    if (!date) throw new BadRequestException('attendanceDate must be a valid date');
    const startTime = normalizeTime(dto.startTime);
    const closeTime = normalizeTime(dto.scheduledCloseTime);
    if (!startTime) throw new BadRequestException('startTime must be HH:MM');
    if (!closeTime) throw new BadRequestException('scheduledCloseTime must be HH:MM');
    const type = dto.attendanceType?.toUpperCase();
    if (!VALID_TYPES.includes(type)) {
      throw new BadRequestException(`attendanceType must be one of ${VALID_TYPES.join(', ')}`);
    }

    const buildingId = dto.buildingId ?? dto.building ?? null;
    if (!this.isAdmin(actor.role)) {
      // Non-admins can only schedule sessions for buildings they're assigned to.
      if (!buildingId) {
        throw new ForbiddenException('buildingId is required for your role');
      }
      const scope = await this.scopedBuildingIds(actor);
      if (scope !== null && !scope.includes(buildingId)) {
        throw new ForbiddenException('You are not assigned to this building');
      }
    }
    if (buildingId) {
      const building = await runSql(`SELECT id FROM buildings WHERE id = $1`, [buildingId]);
      if (!building[0]) throw new NotFoundException('Building not found');
    }

    const status = (dto.status ?? 'SCHEDULED').toUpperCase();
    if (!['SCHEDULED', 'OPEN'].includes(status)) {
      throw new BadRequestException('A new session can only start as SCHEDULED or OPEN');
    }
    if (status === 'OPEN') {
      this.assertRole(actor, OPEN_CLOSE_ROLES);
    }

    return runInTx(async (tx) => {
      let expected = dto.expectedStudents;
      if (expected == null) {
        expected = await this.countExpectedStudents(tx, buildingId);
      }
      const rows = await tx(
        `INSERT INTO attendance_sessions
           (title, attendance_date, start_time, scheduled_close_time, attendance_type,
            building_id, expected_students, instructions, status, session_type, created_by)
         VALUES ($1,$2,$3::time,$4::time,$5,$6,$7,$8,$9,$5,$10)
         RETURNING id`,
        [
          dto.title.trim(),
          date,
          startTime,
          closeTime,
          type,
          buildingId,
          expected,
          dto.instructions ?? null,
          status,
          actor.userId,
        ],
      );
      const sessionId = String(rows[0]['id']);
      await this.replaceOfficers(tx, sessionId, dto.officerIds ?? []);
      await this.logAudit(tx, sessionId, 'SESSION_CREATED', actor, {
        title: dto.title,
        attendanceDate: date,
        startTime,
        scheduledCloseTime: closeTime,
        attendanceType: type,
        buildingId,
        expectedStudents: expected,
      });
      return this.sessionInTx(tx, sessionId);
    });
  }

  private async countExpectedStudents(tx: Tx, buildingId: string | null): Promise<number> {
    if (!buildingId) {
      const all = await tx(`SELECT COUNT(*)::int AS c FROM students`);
      return Number(all[0]?.['c'] ?? 0);
    }
    const rows = await tx(
      `SELECT COUNT(DISTINCT a.student_id)::int AS c
       FROM allocations a
       INNER JOIN beds bd ON bd.id = a.bed_id
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       WHERE a.status = 'ACTIVE' AND f.building_id = $1::uuid`,
      [buildingId],
    );
    return Number(rows[0]?.['c'] ?? 0);
  }

  private async replaceOfficers(
    tx: Tx,
    sessionId: string,
    officerIds: string[],
  ): Promise<void> {
    await tx(
      `DELETE FROM attendance_session_officers WHERE session_id = $1::uuid`,
      [sessionId],
    );
    for (const officerId of officerIds) {
      if (!officerId) continue;
      const exists = await tx(`SELECT id FROM users WHERE id = $1::uuid LIMIT 1`, [officerId]);
      if (!exists[0]) continue;
      await tx(
        `INSERT INTO attendance_session_officers (session_id, user_id)
         VALUES ($1::uuid, $2::uuid)
         ON CONFLICT (session_id, user_id) DO NOTHING`,
        [sessionId, officerId],
      );
    }
  }

  async updateSession(sessionId: string, dto: UpdateAttendanceSessionDto, actor: Actor) {
    this.assertRole(actor, MANAGE_ROLES);
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      await this.assertBuildingAccess(tx, actor, this.buildingIdOf(session));
      const status = String(session['status'] ?? 'SCHEDULED');
      if (status === 'CLOSED' || status === 'FINALIZED') {
        throw new ConflictException(
          `Session is ${status}; reopen it before making changes`,
        );
      }
      if (dto.status === 'CANCELLED') {
        if (status === 'OPEN') {
          throw new ConflictException('Close the open session before cancelling');
        }
        await tx(
          `UPDATE attendance_sessions
           SET status = 'CANCELLED', cancel_reason = $2, cancelled_by = $3,
               cancelled_at = NOW(), updated_at = NOW()
           WHERE id = $1::uuid`,
          [sessionId, dto.cancelReason ?? null, actor.userId],
        );
        await this.logAudit(tx, sessionId, 'SESSION_CANCELLED', actor, {
          reason: dto.cancelReason ?? null,
        });
        return this.sessionInTx(tx, sessionId);
      }

      const sets: string[] = [];
      const params: unknown[] = [];
      const push = (col: string, val: unknown) => {
        if (val === undefined) return;
        params.push(val);
        sets.push(`${col} = $${params.length}`);
      };
      if (dto.title !== undefined) push('title', dto.title.trim());
      if (dto.attendanceDate !== undefined) {
        const date = toDateString(dto.attendanceDate);
        if (!date) throw new BadRequestException('Invalid attendanceDate');
        push('attendance_date', date);
      }
      if (dto.startTime !== undefined) {
        const t = normalizeTime(dto.startTime);
        if (!t) throw new BadRequestException('Invalid startTime');
        params.push(t);
        sets.push(`start_time = $${params.length}::time`);
      }
      if (dto.scheduledCloseTime !== undefined) {
        const t = normalizeTime(dto.scheduledCloseTime);
        if (!t) throw new BadRequestException('Invalid scheduledCloseTime');
        params.push(t);
        sets.push(`scheduled_close_time = $${params.length}::time`);
      }
      if (dto.attendanceType !== undefined) {
        const type = dto.attendanceType.toUpperCase();
        if (!VALID_TYPES.includes(type)) throw new BadRequestException('Invalid attendanceType');
        push('attendance_type', type);
        push('session_type', type);
      }
      if (dto.buildingId !== undefined) push('building_id', dto.buildingId);
      if (dto.expectedStudents !== undefined) push('expected_students', dto.expectedStudents);
      if (dto.instructions !== undefined) push('instructions', dto.instructions);
      if (sets.length > 0) {
        sets.push('updated_at = NOW()');
        params.push(sessionId);
        await tx(
          `UPDATE attendance_sessions SET ${sets.join(', ')} WHERE id = $${params.length}::uuid`,
          params,
        );
      }
      if (dto.officerIds !== undefined) {
        await this.replaceOfficers(tx, sessionId, dto.officerIds);
      }
      await this.logAudit(tx, sessionId, 'SESSION_UPDATED', actor, {
        changes: dto as unknown as Record<string, unknown>,
      });
      return this.sessionInTx(tx, sessionId);
    });
  }

  async cancelSession(sessionId: string, reason: string | undefined, actor: Actor) {
    return this.updateSession(
      sessionId,
      { status: 'CANCELLED', cancelReason: reason },
      actor,
    );
  }

  // =========================================================================
  // OPEN
  // =========================================================================

  async openSession(sessionId: string, actor: Actor, notes?: string) {
    this.assertRole(actor, OPEN_CLOSE_ROLES);
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      const buildingId = this.buildingIdOf(session);
      await this.assertBuildingAccess(tx, actor, buildingId);

      const status = String(session['status'] ?? 'SCHEDULED');
      if (status === 'OPEN') {
        throw new ConflictException('Session is already OPEN');
      }
      if (status !== 'SCHEDULED') {
        throw new ConflictException(
          `Only SCHEDULED sessions can be opened (current: ${status})`,
        );
      }
      // Scheduled eligibility: the session date must not be in the past.
      // Compare against the database's current date so DATE columns stay
      // timezone-consistent with whatever the client scheduled.
      const date =
        (session['attendance_date_text'] as string | undefined) ??
        toDateString(session['attendance_date'] as string | Date | null);
      if (date) {
        const todayRow = await tx(`SELECT CURRENT_DATE::text AS d`);
        const today = String(todayRow[0]?.['d'] ?? '');
        if (today && date < today) {
          throw new ConflictException(
            `Session was scheduled for ${date}; past sessions cannot be opened`,
          );
        }
      }
      // Duplicate-open guard at the building/type level.
      if (buildingId) {
        const open = await tx(
          `SELECT id FROM attendance_sessions
           WHERE building_id = $1::uuid AND attendance_type = $2
             AND status = 'OPEN' AND id <> $3::uuid LIMIT 1`,
          [buildingId, String(session['attendance_type'] ?? 'NIGHT'), sessionId],
        );
        if (open[0]) {
          throw new ConflictException(
            'Another session for this building and attendance type is already OPEN',
          );
        }
      }
      const updated = await tx(
        `UPDATE attendance_sessions
         SET status = 'OPEN', opened_by = $2, opened_at = NOW(), updated_at = NOW()
         WHERE id = $1::uuid AND status = 'SCHEDULED'
         RETURNING id`,
        [sessionId, actor.userId],
      );
      if (!updated[0]) {
        throw new ConflictException('Session could not be opened (concurrent change)');
      }
      await this.logAudit(tx, sessionId, 'SESSION_OPENED', actor, {
        openedAt: new Date().toISOString(),
        notes: notes ?? null,
      });

      // Notify assigned supervisors + attendance officers.
      const recipientIds = new Set<string>();
      if (buildingId) {
        const supervisors = await tx(
          `SELECT supervisor_id FROM supervisor_building_assignments
           WHERE building_id = $1::uuid AND is_active = TRUE`,
          [buildingId],
        );
        for (const r of supervisors) recipientIds.add(String(r['supervisor_id']));
        const proctors = await tx(
          `SELECT proctor_id FROM proctor_building_assignments
           WHERE building_id = $1::uuid AND is_active = TRUE`,
          [buildingId],
        );
        for (const r of proctors) recipientIds.add(String(r['proctor_id']));
      }
      const officers = await tx(
        `SELECT user_id FROM attendance_session_officers WHERE session_id = $1::uuid`,
        [sessionId],
      );
      for (const r of officers) recipientIds.add(String(r['user_id']));
      await this.notifyMany(tx, [...recipientIds], {
        title: 'Attendance session opened',
        message: `Session "${session['title'] ?? 'Attendance'}" is now OPEN for recording.`,
      });

      return this.sessionInTx(tx, sessionId);
    });
  }

  // =========================================================================
  // RECORD ATTENDANCE
  // =========================================================================

  async recordAttendance(
    sessionId: string,
    dto: RecordAttendanceDto,
    actor: Actor,
  ) {
    this.assertRole(actor, RECORD_ROLES);
    const status = dto.status?.toUpperCase();
    if (!VALID_ATTENDANCE.includes(status)) {
      throw new BadRequestException(
        `status must be one of ${VALID_ATTENDANCE.join(', ')}`,
      );
    }
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      const buildingId = this.buildingIdOf(session);
      const sessionStatus = String(session['status'] ?? 'SCHEDULED');
      if (sessionStatus !== 'OPEN') {
        throw new ConflictException(
          `Attendance can only be recorded while the session is OPEN (current: ${sessionStatus})`,
        );
      }
      const allowed = await this.isSessionOfficer(tx, actor, sessionId, buildingId);
      if (!allowed) {
        throw new ForbiddenException('You are not authorized to record for this session');
      }

      const studentCode = (dto.studentId ?? dto.studentNumber ?? '').trim();
      if (!studentCode) {
        throw new BadRequestException('studentId or studentNumber is required');
      }
      const students = await tx(
        `SELECT id, student_id, full_name FROM students
         WHERE LOWER(student_id) = LOWER($1) OR id::text = $1 LIMIT 1`,
        [studentCode],
      );
      if (!students[0]) throw new NotFoundException('Student not found');
      const studentId = String(students[0]['id']);

      const remarks = (dto.remarks ?? dto.notes ?? '').trim() || null;
      const verified = dto.verified === true;
      const existing = await tx(
        `SELECT id, status FROM attendance_records
         WHERE session_id = $1::uuid AND student_id = $2::uuid LIMIT 1`,
        [sessionId, studentId],
      );
      if (existing[0]) {
        // Prevent duplicates: update the existing record instead of inserting
        // a second one, recording the change in audit.
        const prevStatus = String(existing[0]['status'] ?? '');
        if (prevStatus === status && !verified) {
          throw new ConflictException(
            `Attendance for student '${students[0]['student_id']}' is already recorded as ${status}`,
          );
        }
        const upd = await tx(
          `UPDATE attendance_records
           SET status = $2, notes = COALESCE($3, notes),
               recorded_by = $4, created_at = NOW(),
               verified = $5, verified_by = CASE WHEN $5 THEN $6::uuid ELSE verified_by END,
               verified_at = CASE WHEN $5 THEN NOW() ELSE verified_at END,
               updated_at = NOW()
           WHERE id = $1::uuid
           RETURNING id, session_id, student_id, status, notes, recorded_by, created_at, verified, verified_at`,
          [String(existing[0]['id']), status, remarks, actor.userId, verified, actor.userId],
        );
        await this.logAudit(tx, sessionId, 'ATTENDANCE_UPDATED', actor, {
          studentId,
          studentCode: String(students[0]['student_id']),
          previousStatus: prevStatus,
          status,
          verified,
        });
        return this.mapRecord(upd[0], students[0]);
      }

      const inserted = await tx(
        `INSERT INTO attendance_records
           (session_id, student_id, status, notes, recorded_by, created_at, verified, verified_by, verified_at)
         VALUES ($1::uuid, $2::uuid, $3, $4, $5, NOW(), $6, CASE WHEN $6 THEN $5::uuid END, CASE WHEN $6 THEN NOW() END)
         RETURNING id, session_id, student_id, status, notes, recorded_by, created_at, verified, verified_at`,
        [sessionId, studentId, status, remarks, actor.userId, verified],
      );
      await this.logAudit(tx, sessionId, 'ATTENDANCE_RECORDED', actor, {
        studentId,
        studentCode: String(students[0]['student_id']),
        status,
        verified,
      });
      return this.mapRecord(inserted[0], students[0]);
    });
  }

  private mapRecord(row: Record<string, unknown>, student?: Record<string, unknown>) {
    return {
      id: String(row['id']),
      sessionId: String(row['session_id']),
      studentId: String(row['student_id']),
      studentCode: student?.['student_id'] ? String(student['student_id']) : null,
      studentName: student?.['full_name'] ? String(student['full_name']) : null,
      status: String(row['status']),
      remarks: row['notes'] ? String(row['notes']) : null,
      recordedBy: row['recorded_by'] ? String(row['recorded_by']) : null,
      recordedAt: row['created_at'] ? String(row['created_at']) : null,
      verified: row['verified'] === true,
      verifiedAt: row['verified_at'] ? String(row['verified_at']) : null,
    };
  }

  async setVerification(
    sessionId: string,
    recordId: string,
    verified: boolean,
    actor: Actor,
  ) {
    this.assertRole(actor, RECORD_ROLES);
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      const buildingId = this.buildingIdOf(session);
      const allowed = await this.isSessionOfficer(tx, actor, sessionId, buildingId);
      if (!allowed) throw new ForbiddenException('Not authorized for this session');
      const rows = await tx(
        `UPDATE attendance_records
         SET verified = $3,
             verified_by = CASE WHEN $3 THEN $4::uuid ELSE NULL END,
             verified_at = CASE WHEN $3 THEN NOW() ELSE NULL END,
             updated_at = NOW()
         WHERE id = $1::uuid AND session_id = $2::uuid
         RETURNING id, session_id, student_id, status, notes, recorded_by, created_at, verified, verified_at`,
        [recordId, sessionId, verified, actor.userId],
      );
      if (!rows[0]) throw new NotFoundException('Attendance record not found');
      await this.logAudit(tx, sessionId, 'ATTENDANCE_VERIFIED', actor, {
        recordId,
        verified,
      });
      return rows[0];
    });
  }

  // =========================================================================
  // CLOSE (transactional, policy-aware)
  // =========================================================================

  async previewCloseSummary(sessionId: string, actor: Actor) {
    const session = await this.getSessionOr404(sessionId);
    const buildingId = this.buildingIdOf(session);
    await this.assertBuildingAccess(
      async (q, p) => runSql(q, p),
      actor,
      buildingId,
    );
    return this.buildSummary(sessionId);
  }

  async closeSession(sessionId: string, dto: CloseAttendanceSessionDto, actor: Actor) {
    this.assertRole(actor, OPEN_CLOSE_ROLES);
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      const buildingId = this.buildingIdOf(session);
      await this.assertBuildingAccess(tx, actor, buildingId);
      const status = String(session['status'] ?? 'SCHEDULED');
      if (status !== 'OPEN') {
        throw new ConflictException(
          `Only OPEN sessions can be closed (current: ${status})`,
        );
      }

      // Lock the records for this session so the summary is consistent.
      await tx(
        `SELECT id FROM attendance_records WHERE session_id = $1::uuid FOR UPDATE`,
        [sessionId],
      );
      const summary = await this.buildSummaryInTx(tx, sessionId);

      // Missing-record handling: require an explicit policy resolution or override.
      if (summary.unrecorded > 0) {
        const resolution = dto.missingResolution?.toUpperCase() as
          | MissingResolution
          | undefined;
        if (!resolution) {
          throw new ConflictException({
            message: `${summary.unrecorded} student(s) have no recorded attendance. Provide missingResolution (ABSENT, EXCUSED or OVERRIDE) or an override acknowledgement.`,
            summary,
          });
        }
        if (resolution === 'OVERRIDE' && dto.override !== true) {
          throw new ConflictException(
            'An explicit override acknowledgement is required to close with unrecorded students',
          );
        }
        if (resolution === 'OVERRIDE' && !dto.overrideReason) {
          throw new ConflictException(
            'overrideReason is required when resolving missing attendance with OVERRIDE',
          );
        }
        if (!this.isAdmin(actor.role) && resolution === 'OVERRIDE') {
          throw new ForbiddenException(
            'Only an administrator may override unrecorded attendance',
          );
        }
        // Apply the policy resolution to unrecorded students explicitly.
        if (resolution === 'ABSENT' || resolution === 'EXCUSED') {
          const studentStatus = resolution === 'ABSENT' ? 'ABSENT' : 'EXCUSED';
          await tx(
            `WITH expected AS (
               SELECT a.student_id
               FROM allocations a
               INNER JOIN beds bd ON bd.id = a.bed_id
               INNER JOIN rooms r ON r.id = bd.room_id
               INNER JOIN floors f ON f.id = r.floor_id
               WHERE a.status = 'ACTIVE'
                 AND ($2::uuid IS NULL OR f.building_id = $2::uuid)
             )
             INSERT INTO attendance_records (session_id, student_id, status, notes, recorded_by, created_at, verified, verified_at)
             SELECT $1::uuid, e.student_id, $3, 'Resolved at close by policy', $4::uuid, NOW(), TRUE, NOW()
             FROM expected e
             WHERE NOT EXISTS (
               SELECT 1 FROM attendance_records ar
               WHERE ar.session_id = $1::uuid AND ar.student_id = e.student_id
             )
             ON CONFLICT (session_id, student_id) DO NOTHING`,
            [sessionId, buildingId, studentStatus, actor.userId],
          );
        }
      }

      // Optional: mark unverified records as verified when requested.
      if (dto.markUnverifiedAsPresent === true) {
        await tx(
          `UPDATE attendance_records
           SET verified = TRUE, verified_by = $2::uuid, verified_at = NOW(), updated_at = NOW()
           WHERE session_id = $1::uuid AND verified = FALSE`,
          [sessionId, actor.userId],
        );
      }

      const finalSummary = await this.buildSummaryInTx(tx, sessionId);
      const closed = await tx(
        `UPDATE attendance_sessions
         SET status = 'CLOSED', closed_by = $2::uuid, closed_at = NOW(),
             close_summary = $3::jsonb, updated_at = NOW()
         WHERE id = $1::uuid AND status = 'OPEN'
         RETURNING id`,
        [
          sessionId,
          actor.userId,
          JSON.stringify({
            ...finalSummary,
            missingResolution: dto.missingResolution ?? null,
            override: dto.override === true,
            overrideReason: dto.overrideReason ?? null,
            notes: dto.notes ?? null,
            closedBy: actor.userId,
          }),
        ],
      );
      if (!closed[0]) {
        throw new ConflictException('Session was closed concurrently by another user');
      }
      await this.logAudit(tx, sessionId, 'SESSION_CLOSED', actor, {
        summary: finalSummary,
        missingResolution: dto.missingResolution ?? null,
        override: dto.override === true,
        overrideReason: dto.overrideReason ?? null,
        notes: dto.notes ?? null,
      });

      // Notify admins and supervisors.
      const recipientIds = new Set<string>();
      const admins = await tx(
        `SELECT u.id FROM users u INNER JOIN roles r ON r.id = u.role_id
         WHERE r.name IN ('ADMIN','DIRECTOR') AND u.is_active = TRUE`,
      );
      for (const r of admins) recipientIds.add(String(r['id']));
      if (buildingId) {
        const supervisors = await tx(
          `SELECT supervisor_id FROM supervisor_building_assignments
           WHERE building_id = $1::uuid AND is_active = TRUE`,
          [buildingId],
        );
        for (const r of supervisors) recipientIds.add(String(r['supervisor_id']));
      }
      recipientIds.delete(actor.userId);
      await this.notifyMany(tx, [...recipientIds], {
        title: 'Attendance session closed',
        message: `Session "${session['title'] ?? 'Attendance'}" closed: ${finalSummary.present} present, ${finalSummary.absent} absent, ${finalSummary.late} late, ${finalSummary.excused} excused, ${finalSummary.unrecorded} unrecorded.`,
      });

      return this.sessionInTx(tx, sessionId);
    });
  }

  async finalizeSession(sessionId: string, actor: Actor) {
    this.assertRole(actor, ADMIN_ROLES);
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      const status = String(session['status'] ?? '');
      if (status !== 'CLOSED') {
        throw new ConflictException(
          `Only CLOSED sessions can be finalized (current: ${status})`,
        );
      }
      await tx(
        `UPDATE attendance_sessions SET status = 'FINALIZED', updated_at = NOW()
         WHERE id = $1::uuid`,
        [sessionId],
      );
      await this.logAudit(tx, sessionId, 'SESSION_FINALIZED', actor, {});
      return this.sessionInTx(tx, sessionId);
    });
  }

  // =========================================================================
  // REOPEN (admin only, reason + audit; preserves history)
  // =========================================================================

  async reopenSession(sessionId: string, reason: string, actor: Actor) {
    this.assertRole(actor, REOPEN_ROLES);
    if (!reason || reason.trim().length < 3) {
      throw new BadRequestException('A reopening reason is required');
    }
    return runInTx(async (tx) => {
      const session = await this.lockSession(tx, sessionId);
      const status = String(session['status'] ?? '');
      if (status !== 'CLOSED' && status !== 'FINALIZED') {
        throw new ConflictException(
          `Only CLOSED or FINALIZED sessions can be reopened (current: ${status})`,
        );
      }
      await tx(
        `UPDATE attendance_sessions
         SET status = 'OPEN', reopened_by = $2::uuid, reopened_at = NOW(),
             reopen_reason = $3, reopen_count = reopen_count + 1, updated_at = NOW()
         WHERE id = $1::uuid`,
        [sessionId, actor.userId, reason.trim()],
      );
      await this.logAudit(tx, sessionId, 'SESSION_REOPENED', actor, {
        reason: reason.trim(),
        previousStatus: status,
        previousClosedAt: session['closed_at'] ?? null,
        previousClosedBy: session['closed_by'] ?? null,
      });
      return this.sessionInTx(tx, sessionId);
    });
  }

  // =========================================================================
  // SUMMARY / DETAILS / HISTORY
  // =========================================================================

  private async buildSummary(sessionId: string) {
    return this.buildSummaryInTx(async (q, p) => runSql(q, p), sessionId);
  }

  private async buildSummaryInTx(tx: Tx, sessionId: string) {
    const sessionRow = await tx(
      `SELECT id, title, building_id, attendance_type, expected_students FROM attendance_sessions WHERE id = $1::uuid`,
      [sessionId],
    );
    const buildingId = sessionRow[0]?.['building_id']
      ? String(sessionRow[0]['building_id'])
      : null;

    const counts = await tx(
      `SELECT
         COUNT(*)::int AS recorded,
         COUNT(*) FILTER (WHERE status = 'PRESENT')::int AS present,
         COUNT(*) FILTER (WHERE status = 'ABSENT')::int AS absent,
         COUNT(*) FILTER (WHERE status = 'LATE')::int AS late,
         COUNT(*) FILTER (WHERE status = 'EXCUSED')::int AS excused,
         COUNT(*) FILTER (WHERE verified = FALSE)::int AS unverified
       FROM attendance_records WHERE session_id = $1::uuid`,
      [sessionId],
    );
    const c = counts[0] ?? {};

    // Expected students = active allocations in the session's building (or all
    // registered students when the session has no building).
    const expectedRow = await tx(
      `SELECT COUNT(DISTINCT a.student_id)::int AS c
       FROM allocations a
       INNER JOIN beds bd ON bd.id = a.bed_id
       INNER JOIN rooms r ON r.id = bd.room_id
       INNER JOIN floors f ON f.id = r.floor_id
       WHERE a.status = 'ACTIVE'
         AND ($1::uuid IS NULL OR f.building_id = $1::uuid)`,
      [buildingId],
    );
    const expectedActive = Number(expectedRow[0]?.['c'] ?? 0);
    const expected = Math.max(
      expectedActive,
      Number(sessionRow[0]?.['expected_students'] ?? 0),
    );

    const unrecordedRows = await tx(
      `WITH expected AS (
         SELECT DISTINCT a.student_id
         FROM allocations a
         INNER JOIN beds bd ON bd.id = a.bed_id
         INNER JOIN rooms r ON r.id = bd.room_id
         INNER JOIN floors f ON f.id = r.floor_id
         WHERE a.status = 'ACTIVE'
           AND ($1::uuid IS NULL OR f.building_id = $1::uuid)
       )
       SELECT s.student_id AS student_code, s.full_name, s.id AS student_db_id
       FROM expected e
       INNER JOIN students s ON s.id = e.student_id
       WHERE NOT EXISTS (
         SELECT 1 FROM attendance_records ar
         WHERE ar.session_id = $2::uuid AND ar.student_id = e.student_id
       )
       ORDER BY s.student_id ASC`,
      [buildingId, sessionId],
    );

    const unverifiedRows = await tx(
      `SELECT ar.id, s.student_id AS student_code, s.full_name, ar.status, ar.created_at
       FROM attendance_records ar
       INNER JOIN students s ON s.id = ar.student_id
       WHERE ar.session_id = $1::uuid AND ar.verified = FALSE
       ORDER BY s.student_id ASC`,
      [sessionId],
    );

    const recorded = Number(c['recorded'] ?? 0);
    const present = Number(c['present'] ?? 0);
    const absent = Number(c['absent'] ?? 0);
    const late = Number(c['late'] ?? 0);
    const excused = Number(c['excused'] ?? 0);
    const unverified = Number(c['unverified'] ?? 0);
    const unrecorded = Math.max(0, expected - recorded);

    return {
      expectedStudents: expected,
      totalStudents: expected,
      recorded,
      present,
      absent,
      late,
      excused,
      unrecorded,
      unverified,
      completionPercentage: expected === 0
        ? 0
        : Number(((recorded / expected) * 100).toFixed(1)),
      unrecordedStudents: unrecordedRows.map((r) => ({
        studentDbId: String(r['student_db_id']),
        studentCode: String(r['student_code']),
        fullName: String(r['full_name']),
      })),
      unverifiedRecords: unverifiedRows.map((r) => ({
        recordId: String(r['id']),
        studentCode: String(r['student_code']),
        fullName: String(r['full_name']),
        status: String(r['status']),
        recordedAt: r['created_at'] ? String(r['created_at']) : null,
      })),
    };
  }

  async getSessionDetails(sessionId: string, actor: Actor) {
    const session = await this.getSessionOr404(sessionId);
    const buildingId = this.buildingIdOf(session);
    await this.assertBuildingAccess(async (q, p) => runSql(q, p), actor, buildingId);
    const summary = await this.buildSummary(sessionId);
    const records = await runSql(
      `SELECT ar.id, ar.session_id, ar.student_id, ar.status, ar.notes,
              ar.recorded_by, ar.created_at, ar.verified, ar.verified_at,
              s.student_id AS student_code, s.full_name, s.gender,
              u.email AS recorded_by_email,
              v.email AS verified_by_email
       FROM attendance_records ar
       INNER JOIN students s ON s.id = ar.student_id
       LEFT JOIN users u ON u.id = ar.recorded_by
       LEFT JOIN users v ON v.id = ar.verified_by
       WHERE ar.session_id = $1::uuid
       ORDER BY s.student_id ASC`,
      [sessionId],
    );
    const officers = await runSql(
      `SELECT o.user_id, u.email, r.name AS role
       FROM attendance_session_officers o
       INNER JOIN users u ON u.id = o.user_id
       LEFT JOIN roles r ON r.id = u.role_id
       WHERE o.session_id = $1::uuid`,
      [sessionId],
    );
    const audit = await runSql(
      `SELECT a.id, a.action, a.actor_role, a.details, a.created_at, u.email AS actor_email
       FROM attendance_audit_log a
       LEFT JOIN users u ON u.id = a.actor_id
       WHERE a.session_id = $1::uuid
       ORDER BY a.created_at DESC`,
      [sessionId],
    );
    const sessionWithNames = await this.sessionInTx(
      async (q, p) => runSql(q, p),
      sessionId,
    );
    return {
      ...sessionWithNames,
      records: records.map((r) => ({
        id: String(r['id']),
        sessionId: String(r['session_id']),
        studentDbId: String(r['student_id']),
        studentCode: String(r['student_code']),
        fullName: String(r['full_name']),
        gender: r['gender'] ? String(r['gender']) : null,
        status: String(r['status']),
        remarks: r['notes'] ? String(r['notes']) : null,
        recordedBy: r['recorded_by'] ? String(r['recorded_by']) : null,
        recordedByEmail: r['recorded_by_email'] ? String(r['recorded_by_email']) : null,
        recordedAt: r['created_at'] ? String(r['created_at']) : null,
        verified: r['verified'] === true,
        verifiedByEmail: r['verified_by_email'] ? String(r['verified_by_email']) : null,
        verifiedAt: r['verified_at'] ? String(r['verified_at']) : null,
      })),
      officers: officers.map((o) => ({
        userId: String(o['user_id']),
        email: o['email'] ? String(o['email']) : null,
        role: o['role'] ? String(o['role']) : null,
      })),
      auditTimeline: audit.map((a) => ({
        id: String(a['id']),
        action: String(a['action']),
        actorRole: a['actor_role'] ? String(a['actor_role']) : null,
        actorEmail: a['actor_email'] ? String(a['actor_email']) : null,
        details: typeof a['details'] === 'string' ? JSON.parse(a['details']) : a['details'],
        createdAt: a['created_at'] ? String(a['created_at']) : null,
      })),
      summary,
    };
  }

  async listSessions(query: {
    from?: string;
    to?: string;
    buildingId?: string;
    attendanceType?: string;
    status?: string;
    search?: string;
    page?: number;
    limit?: number;
  }, actor: Actor) {
    const page = Math.max(1, query.page ?? 1);
    const limit = Math.min(200, Math.max(1, query.limit ?? 25));
    const offset = (page - 1) * limit;
    const params: unknown[] = [];
    const where: string[] = [];
    const scope = await this.scopedBuildingIds(actor);
    if (actor.role === 'STUDENT') {
      // Students only see sessions for their own building (via active allocation).
      params.push(actor.userId);
      where.push(`EXISTS (
        SELECT 1 FROM students s
        INNER JOIN allocations a ON a.student_id = s.id AND a.status = 'ACTIVE'
        INNER JOIN beds bd ON bd.id = a.bed_id
        INNER JOIN rooms r ON r.id = bd.room_id
        INNER JOIN floors f ON f.id = r.floor_id
        WHERE s.user_id = $${params.length}::uuid AND f.building_id = NULLIF(ses.building_id, '')
      )`);
    } else if (scope !== null) {
      if (scope.length === 0) return { items: [], total: 0, page, limit, totalPages: 0 };
      params.push(scope);
      where.push(`ses.building_id = ANY($${params.length}::uuid[])`);
    }
    if (query.from) {
      params.push(toDateString(query.from));
      where.push(`ses.attendance_date >= $${params.length}::date`);
    }
    if (query.to) {
      params.push(toDateString(query.to));
      where.push(`ses.attendance_date <= $${params.length}::date`);
    }
    if (query.buildingId) {
      params.push(query.buildingId);
      where.push(`ses.building_id = $${params.length}::uuid`);
    }
    if (query.attendanceType) {
      params.push(query.attendanceType.toUpperCase());
      where.push(`ses.attendance_type = $${params.length}`);
    }
    if (query.status) {
      params.push(query.status.toUpperCase());
      where.push(`ses.status = $${params.length}`);
    }
    if (query.search?.trim()) {
      params.push(`%${query.search.trim()}%`);
      where.push(
        `(COALESCE(ses.title,'') ILIKE $${params.length} OR COALESCE(b.code,'') ILIKE $${params.length} OR COALESCE(b.name,'') ILIKE $${params.length})`,
      );
    }
    const whereClause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const base = `
      FROM attendance_sessions ses
      LEFT JOIN buildings b ON b.id = ses.building_id
      LEFT JOIN users ou ON ou.id = ses.opened_by
      LEFT JOIN users cu ON cu.id = ses.closed_by
    `;
    const countRows = await runSql(
      `SELECT COUNT(*)::int AS total ${base} ${whereClause}`,
      params,
    );
    const total = Number(countRows[0]?.['total'] ?? 0);
    const dataParams = [...params, limit, offset];
    const rows = await runSql(
      `SELECT ses.*, b.code AS building_code, b.name AS building_name,
              ou.email AS opened_by_email, cu.email AS closed_by_email,
              COALESCE(st.expected, 0)::int AS expected,
              COALESCE(st.recorded, 0)::int AS recorded,
              COALESCE(st.present, 0)::int AS present,
              COALESCE(st.absent, 0)::int AS absent,
              COALESCE(st.late, 0)::int AS late,
              COALESCE(st.excused, 0)::int AS excused,
              COALESCE(st.unverified, 0)::int AS unverified
       ${base}
       LEFT JOIN LATERAL (
         SELECT ses2.expected_students AS expected,
                COUNT(ar.id)::int AS recorded,
                COUNT(ar.id) FILTER (WHERE ar.status = 'PRESENT')::int AS present,
                COUNT(ar.id) FILTER (WHERE ar.status = 'ABSENT')::int AS absent,
                COUNT(ar.id) FILTER (WHERE ar.status = 'LATE')::int AS late,
                COUNT(ar.id) FILTER (WHERE ar.status = 'EXCUSED')::int AS excused,
                COUNT(ar.id) FILTER (WHERE ar.verified = FALSE)::int AS unverified
         FROM attendance_sessions ses2
         LEFT JOIN attendance_records ar ON ar.session_id = ses2.id
         WHERE ses2.id = ses.id
         GROUP BY ses2.expected_students
       ) st ON TRUE
       ${whereClause}
       ORDER BY ses.attendance_date DESC, COALESCE(ses.start_time, '00:00'::time) DESC, ses.created_at DESC
       LIMIT $${dataParams.length - 1} OFFSET $${dataParams.length}`,
      dataParams,
    );
    return {
      items: rows.map((r) => this.mapSessionRow(r)),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  async getActiveSession(actor: Actor) {
    const scope = await this.scopedBuildingIds(actor);
    const params: unknown[] = [];
    let where = `WHERE ses.status = 'OPEN'`;
    if (scope !== null) {
      if (scope.length === 0) return null;
      params.push(scope);
      where += ` AND ses.building_id = ANY($1::uuid[])`;
    }
    return runInTx(async (tx) => {
      const rows = await tx(
        `SELECT ses.*, b.code AS building_code, b.name AS building_name,
                ou.email AS opened_by_email,
                (SELECT COUNT(*)::int FROM attendance_records ar WHERE ar.session_id = ses.id) AS recorded
         FROM attendance_sessions ses
         LEFT JOIN buildings b ON b.id = ses.building_id
         LEFT JOIN users ou ON ou.id = ses.opened_by
         ${where}
         ORDER BY ses.opened_at DESC NULLS LAST LIMIT 1`,
        params,
      );
      if (!rows[0]) return null;
      return this.sessionInTx(tx, String(rows[0]['id']));
    });
  }

  // =========================================================================
  // PROCTOR DASHBOARD
  // =========================================================================

  async dashboard(actor: Actor) {
    const scope = await this.scopedBuildingIds(actor);
    const today = toDateString(new Date());
    if (scope !== null && scope.length === 0) {
      return this.emptyDashboard();
    }
    const scopedParams: unknown[] = scope !== null ? [scope] : [];
    const scopedCondition = scope !== null
      ? ' AND ses.building_id = ANY($1::uuid[])'
      : '';

    const dateParams: unknown[] = [today];
    const dateScope = scope !== null ? ' AND ses.building_id = ANY($2::uuid[])' : '';
    if (scope !== null) dateParams.push(scope);

    const todays = await runSql(
      `SELECT COUNT(*)::int AS c FROM attendance_sessions ses
       WHERE ses.attendance_date = $1::date${dateScope}`,
      dateParams,
    );
    const activeCount = await runSql(
      `SELECT COUNT(*)::int AS c FROM attendance_sessions ses
       WHERE ses.status = 'OPEN'${scopedCondition}`,
      scopedParams,
    );
    const closedCount = await runSql(
      `SELECT COUNT(*)::int AS c FROM attendance_sessions ses
       WHERE ses.status IN ('CLOSED','FINALIZED') AND ses.attendance_date = $1::date${dateScope}`,
      dateParams,
    );
    const scheduledToday = await runSql(
      `SELECT ses.*, b.code AS building_code, b.name AS building_name,
              ou.email AS opened_by_email
       FROM attendance_sessions ses
       LEFT JOIN buildings b ON b.id = ses.building_id
       LEFT JOIN users ou ON ou.id = ses.opened_by
       WHERE ses.attendance_date = $1::date${dateScope}
       ORDER BY COALESCE(ses.start_time, '00:00'::time) ASC`,
      dateParams,
    );
    const activeSessions = await runSql(
      `SELECT ses.*, b.code AS building_code, b.name AS building_name,
              ou.email AS opened_by_email,
              (SELECT COUNT(*)::int FROM attendance_records ar WHERE ar.session_id = ses.id) AS recorded
       FROM attendance_sessions ses
       LEFT JOIN buildings b ON b.id = ses.building_id
       LEFT JOIN users ou ON ou.id = ses.opened_by
       WHERE ses.status = 'OPEN'${scopedCondition}
       ORDER BY ses.opened_at DESC NULLS LAST`,
      scopedParams,
    );
    const closedToday = await runSql(
      `SELECT ses.*, b.code AS building_code, b.name AS building_name,
              ou.email AS opened_by_email, cu.email AS closed_by_email
       FROM attendance_sessions ses
       LEFT JOIN buildings b ON b.id = ses.building_id
       LEFT JOIN users ou ON ou.id = ses.opened_by
       LEFT JOIN users cu ON cu.id = ses.closed_by
       WHERE ses.status IN ('CLOSED','FINALIZED') AND ses.attendance_date = $1::date${dateScope}
       ORDER BY ses.closed_at DESC NULLS LAST`,
      dateParams,
    );
    const incomplete = await runSql(
      `SELECT ses.id, ses.title, b.code AS building_code, b.name AS building_name,
              ses.expected_students,
              (SELECT COUNT(*)::int FROM attendance_records ar WHERE ar.session_id = ses.id) AS recorded,
              ses.status
       FROM attendance_sessions ses
       LEFT JOIN buildings b ON b.id = ses.building_id
       WHERE (ses.status = 'OPEN' OR ses.attendance_date = $1::date)${dateScope}
         AND (ses.status = 'OPEN' OR
              (SELECT COUNT(*)::int FROM attendance_records ar WHERE ar.session_id = ses.id) < ses.expected_students)`,
      dateParams,
    );
    const repeatedAbsences = await runSql(
      `SELECT s.student_id AS student_code, s.full_name, COUNT(*)::int AS absence_count
       FROM attendance_records ar
       INNER JOIN students s ON s.id = ar.student_id
       INNER JOIN attendance_sessions ses ON ses.id = ar.session_id
       WHERE ar.status = 'ABSENT'
         AND ses.attendance_date >= CURRENT_DATE - INTERVAL '30 days'${scopedCondition}
       GROUP BY s.id
       HAVING COUNT(*) >= 2
       ORDER BY absence_count DESC
       LIMIT 10`,
      scopedParams,
    );
    const completion = await runSql(
      `SELECT COALESCE(SUM(ses.expected_students), 0)::int AS expected,
              COUNT(ar.id)::int AS recorded
       FROM attendance_sessions ses
       LEFT JOIN attendance_records ar ON ar.session_id = ses.id
       WHERE ses.status IN ('CLOSED','FINALIZED')${scopedCondition}`,
      scopedParams,
    );
    const recentParams: unknown[] = scope !== null ? [scope] : [];
    const recentScope = scope !== null
      ? ' AND ses.building_id = ANY($1::uuid[])'
      : '';
    const recent = await runSql(
      `SELECT al.action, al.created_at, al.actor_role, u.email AS actor_email,
              ses.title, b.code AS building_code
       FROM attendance_audit_log al
       INNER JOIN attendance_sessions ses ON ses.id = al.session_id
       LEFT JOIN buildings b ON b.id = ses.building_id
       LEFT JOIN users u ON u.id = al.actor_id
       WHERE TRUE${recentScope}
       ORDER BY al.created_at DESC
       LIMIT 15`,
      recentParams,
    );

    const c = completion[0] ?? {};
    const expectedTotal = Number(c['expected'] ?? 0);
    const recordedTotal = Number(c['recorded'] ?? 0);

    return {
      today,
      todayScheduledCount: Number(todays[0]?.['c'] ?? 0),
      activeCount: Number(activeCount[0]?.['c'] ?? 0),
      closedTodayCount: Number(closedCount[0]?.['c'] ?? 0),
      completionRate:
        expectedTotal === 0
          ? 0
          : Number(((recordedTotal / expectedTotal) * 100).toFixed(1)),
      todayScheduled: scheduledToday.map((r) => this.mapSessionRow(r)),
      activeSessions: activeSessions.map((r) => this.mapSessionRow(r)),
      closedToday: closedToday.map((r) => this.mapSessionRow(r)),
      incompleteAttendance: incomplete.map((r) => ({
        sessionId: String(r['id']),
        title: r['title'] ? String(r['title']) : null,
        buildingCode: r['building_code'] ? String(r['building_code']) : null,
        buildingName: r['building_name'] ? String(r['building_name']) : null,
        expectedStudents: Number(r['expected_students'] ?? 0),
        recorded: Number(r['recorded'] ?? 0),
        status: String(r['status'] ?? ''),
      })),
      repeatedAbsences: repeatedAbsences.map((r) => ({
        studentCode: String(r['student_code']),
        fullName: String(r['full_name']),
        absenceCount: Number(r['absence_count'] ?? 0),
      })),
      recentActivity: recent.map((r) => ({
        action: String(r['action']),
        createdAt: r['created_at'] ? String(r['created_at']) : null,
        actorRole: r['actor_role'] ? String(r['actor_role']) : null,
        actorEmail: r['actor_email'] ? String(r['actor_email']) : null,
        sessionTitle: r['title'] ? String(r['title']) : null,
        buildingCode: r['building_code'] ? String(r['building_code']) : null,
      })),
    };
  }

  private emptyDashboard() {
    return {
      today: toDateString(new Date()),
      todayScheduledCount: 0,
      activeCount: 0,
      closedTodayCount: 0,
      completionRate: 0,
      todayScheduled: [],
      activeSessions: [],
      closedToday: [],
      incompleteAttendance: [],
      repeatedAbsences: [],
      recentActivity: [],
    };
  }

  // =========================================================================
  // Internals
  // =========================================================================

  private buildingIdOf(session: Record<string, unknown>): string | null {
    return session['building_id'] ? String(session['building_id']) : null;
  }

  private async getSessionOr404(sessionId: string): Promise<Record<string, unknown>> {
    const rows = await runSql(
      `SELECT * FROM attendance_sessions WHERE id = $1::uuid LIMIT 1`,
      [sessionId],
    );
    if (!rows[0]) throw new NotFoundException('Attendance session not found');
    return rows[0];
  }

  private async lockSession(tx: Tx, sessionId: string): Promise<Record<string, unknown>> {
    const rows = await tx(
      `SELECT *, to_char(attendance_date, 'YYYY-MM-DD') AS attendance_date_text
       FROM attendance_sessions WHERE id = $1::uuid FOR UPDATE`,
      [sessionId],
    );
    if (!rows[0]) throw new NotFoundException('Attendance session not found');
    return rows[0];
  }

  private async sessionInTx(tx: Tx, sessionId: string): Promise<Record<string, unknown>> {
    const rows = await tx(
      `SELECT ses.*, to_char(ses.attendance_date, 'YYYY-MM-DD') AS attendance_date_text,
              b.code AS building_code, b.name AS building_name,
              ou.email AS opened_by_email, cu.email AS closed_by_email,
              ru.email AS reopened_by_email,
              (SELECT COALESCE(json_agg(json_build_object('userId', o.user_id, 'email', u.email, 'role', r.name)), '[]'::json)
               FROM attendance_session_officers o
               INNER JOIN users u ON u.id = o.user_id
               LEFT JOIN roles r ON r.id = u.role_id
               WHERE o.session_id = ses.id) AS officers
       FROM attendance_sessions ses
       LEFT JOIN buildings b ON b.id = ses.building_id
       LEFT JOIN users ou ON ou.id = ses.opened_by
       LEFT JOIN users cu ON cu.id = ses.closed_by
       LEFT JOIN users ru ON ru.id = ses.reopened_by
       WHERE ses.id = $1::uuid
       LIMIT 1`,
      [sessionId],
    );
    const row = rows[0] ?? {};
    const mapped: Record<string, unknown> = this.mapSessionRow(row);
    mapped['officers'] =
      row['officers'] && typeof row['officers'] === 'string'
        ? JSON.parse(row['officers'])
        : (row['officers'] ?? []);
    return mapped;
  }

  private mapSessionRow(r: Record<string, unknown>) {
    const expected = Number(r['expected'] ?? r['expected_students'] ?? 0);
    const recorded = Number(r['recorded'] ?? 0);
    const present = Number(r['present'] ?? 0);
    const absent = Number(r['absent'] ?? 0);
    const late = Number(r['late'] ?? 0);
    const excused = Number(r['excused'] ?? 0);
    return {
      id: String(r['id']),
      title: r['title'] ? String(r['title']) : String(r['session_type'] ?? 'Attendance'),
      attendanceDate:
        (r['attendance_date_text'] as string | undefined) ??
        toDateString(r['attendance_date'] as string | Date | null),
      startTime: r['start_time'] ? String(r['start_time']).slice(0, 5) : null,
      scheduledCloseTime: r['scheduled_close_time']
        ? String(r['scheduled_close_time']).slice(0, 5)
        : null,
      attendanceType: String(r['attendance_type'] ?? r['session_type'] ?? 'NIGHT'),
      buildingId: r['building_id'] ? String(r['building_id']) : null,
      buildingCode: r['building_code'] ? String(r['building_code']) : null,
      buildingName: r['building_name'] ? String(r['building_name']) : null,
      expectedStudents: expected,
      instructions: r['instructions'] ? String(r['instructions']) : null,
      status: String(r['status'] ?? 'SCHEDULED'),
      openedBy: r['opened_by'] ? String(r['opened_by']) : null,
      openedByEmail: r['opened_by_email'] ? String(r['opened_by_email']) : null,
      openedAt: r['opened_at'] ? String(r['opened_at']) : null,
      closedBy: r['closed_by'] ? String(r['closed_by']) : null,
      closedByEmail: r['closed_by_email'] ? String(r['closed_by_email']) : null,
      closedAt: r['closed_at'] ? String(r['closed_at']) : null,
      reopenedBy: r['reopened_by'] ? String(r['reopened_by']) : null,
      reopenedByEmail: r['reopened_by_email']
        ? String(r['reopened_by_email'])
        : null,
      reopenedAt: r['reopened_at'] ? String(r['reopened_at']) : null,
      reopenReason: r['reopen_reason'] ? String(r['reopen_reason']) : null,
      reopenCount: Number(r['reopen_count'] ?? 0),
      recorded,
      present,
      absent,
      late,
      excused,
      unrecorded: Math.max(0, expected - recorded),
      unverified: Number(r['unverified'] ?? 0),
      completionPercentage: expected === 0
        ? 0
        : Number(((recorded / expected) * 100).toFixed(1)),
      createdBy: r['created_by'] ? String(r['created_by']) : null,
      createdAt: r['created_at'] ? String(r['created_at']) : null,
      updatedAt: r['updated_at'] ? String(r['updated_at']) : null,
    };
  }

  private async logAudit(
    tx: Tx,
    sessionId: string,
    action: string,
    actor: Actor,
    details: Record<string, unknown>,
  ): Promise<void> {
    await tx(
      `INSERT INTO attendance_audit_log (session_id, action, actor_id, actor_role, details)
       VALUES ($1::uuid, $2, $3::uuid, $4, $5::jsonb)`,
      [sessionId, action, actor.userId, actor.role, JSON.stringify(details)],
    );
    await tx(
      `INSERT INTO audit_logs (user_id, action, entity, entity_id, metadata)
       VALUES ($1::uuid, $2, 'attendance_sessions', $3, $4::jsonb)`,
      [actor.userId, action, sessionId, JSON.stringify(details)],
    );
  }

  private async notifyMany(
    tx: Tx,
    userIds: string[],
    payload: { title: string; message: string },
  ): Promise<void> {
    for (const userId of userIds) {
      if (!userId) continue;
      await tx(
        `INSERT INTO notifications (user_id, title, message)
         VALUES ($1::uuid, $2, $3)`,
        [userId, payload.title, payload.message],
      );
    }
  }
}