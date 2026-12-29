import {
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { resolveStudentId as resolveStudentEntity } from '../common/student.util.js';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runInTx, runSql } from '../prisma/db-queries.js';
import { CreateClearanceDto } from './dto/create-clearance.dto.js';
import { InspectClearanceDto } from './dto/inspect-clearance.dto.js';

@Injectable()
export class ClearanceService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async listPending() {
    return runSql(
      `SELECT c.id, c.student_id, c.reason, c.status, c.inspection_passed, c.created_at
       FROM clearances c
       WHERE c.status IN ('PENDING_INSPECTION', 'INSPECTED_PASSED', 'INSPECTED_FAILED')
       ORDER BY c.created_at DESC`,
    );
  }

  async apply(dto: CreateClearanceDto) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;
    const studentId = await this.resolveStudentId(
      String(raw['studentId'] ?? raw['student_id'] ?? ''),
    );
    const reason = (raw['reason'] ?? null) as string | null;

    const rows = await runSql(
      `INSERT INTO clearances (student_id, reason, status, inspection_passed)
       VALUES ($1, $2, 'PENDING_INSPECTION', false)
       RETURNING id, student_id, reason, status, inspection_passed, created_at`,
      [studentId, reason],
    );
    return rows[0];
  }

  private async resolveStudentId(rawStudentId: string): Promise<string> {
    return resolveStudentEntity(rawStudentId);
  }

  async inspect(id: string, inspectorId: string, dto: InspectClearanceDto) {
    const raw = dto as unknown as Record<string, unknown>;
    const explicit = raw['inspectionPassed'] ?? raw['inspection_passed'] ?? raw['passed'];
    const passed =
      explicit !== undefined
        ? Boolean(explicit)
        : Boolean(
            raw['keyReturned'] && raw['propertyIntact'] && raw['paymentCleared'],
          );
    const notes = (raw['notes'] ?? raw['inspectionNotes'] ?? null) as string | null;

    const rows = await runSql(
      `UPDATE clearances
       SET inspected_by = $1,
           inspection_passed = $2,
           inspection_notes = COALESCE($3, inspection_notes),
           inspected_at = NOW(),
           status = CASE WHEN $2 THEN 'INSPECTED_PASSED' ELSE 'INSPECTED_FAILED' END
       WHERE id = $4
       RETURNING id, student_id, status, inspection_passed, inspected_by, inspection_notes, inspected_at`,
      [inspectorId, passed, notes, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Clearance request not found');
    }
    return rows[0];
  }

  async approve(id: string, inspectionPassed: boolean, approverId?: string) {
    return runInTx(async (txRun) => {
      const existing = await txRun(
        `SELECT id, student_id FROM clearances WHERE id = $1 LIMIT 1`,
        [id],
      );
      const clearance = existing[0];
      if (!clearance) {
        throw new NotFoundException('Clearance request not found');
      }

      const studentId = String(clearance['student_id']);

      if (inspectionPassed) {
        const activeAlloc = await txRun(
          `SELECT a.id, a.bed_id, bd.room_id
           FROM allocations a
           INNER JOIN beds bd ON bd.id = a.bed_id
           INNER JOIN rooms b ON b.id = bd.room_id
           WHERE a.student_id = $1 AND a.status = 'ACTIVE'
           LIMIT 1`,
          [studentId],
        );
        const alloc = activeAlloc[0];

        if (alloc?.['room_id']) {
          const openMaint = await txRun(
            `SELECT id FROM maintenance_requests
             WHERE room_id = $1 AND status NOT IN ('RESOLVED', 'CLOSED', 'CANCELLED')
             LIMIT 1`,
            [alloc['room_id']],
          );
          if (openMaint[0]) {
            throw new ConflictException('Cannot approve clearance while room has open maintenance requests');
          }
        }

        if (alloc) {
          await txRun(
            `UPDATE allocations SET status = 'COMPLETED', end_date = CURRENT_DATE WHERE id = $1`,
            [alloc['id']],
          );
          await txRun(
            `UPDATE beds SET status = 'AVAILABLE' WHERE id = $1`,
            [alloc['bed_id']],
          );
        }
      }

      const nextStatus = inspectionPassed ? 'APPROVED' : 'REJECTED';
      const updated = await txRun(
        `UPDATE clearances
         SET status = $1,
             inspection_passed = $2,
             approved_at = CASE WHEN $2 THEN NOW() ELSE approved_at END
         WHERE id = $3
         RETURNING id, student_id, status, inspection_passed, approved_at`,
        [nextStatus, inspectionPassed, id],
      );

      await txRun(
        `INSERT INTO audit_logs (actor_id, action, entity, entity_id, details)
         VALUES ($1, $2, 'clearance', $3, $4::jsonb)`,
        [
          approverId ?? null,
          inspectionPassed ? 'CLEARANCE_APPROVED' : 'CLEARANCE_REJECTED',
          id,
          JSON.stringify({ studentId, inspectionPassed }),
        ],
      ).catch(() => undefined);

      return updated[0];
    });
  }
}
