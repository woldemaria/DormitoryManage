# Attendance Session Lifecycle

Complete, secure attendance session management for the Woldia University
Dormitory Management System. Builds on the existing `attendance_sessions` /
`attendance_records` tables and the existing `attendance` controller/service;
no duplicate modules were created.

---

## 1. Existing state reused

| Area          | Existing                                                                                     | Extended by this work                                                                                                                                                                   |
| ------------- | -------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sessions      | `attendance_sessions` (session_date, session_type, created_by) + `POST /attendance/sessions` | title, attendance date, start/scheduled-close time, type, building, expected students, instructions, lifecycle status, opened/closed/reopened by+at, reopen reason/count, close summary |
| Records       | `attendance_records` (status, notes, recorded_by, created) + `POST /attendance/records`      | verification flags (`verified`, `verified_by`, `verified_at`), lifecycle-guarded recording                                                                                              |
| Check-in      | `POST /attendance/check-in`, `GET /attendance/report`, `GET /attendance/me`                  | unchanged — legacy routes still work                                                                                                                                                    |
| Notifications | `notifications` table                                                                        | open/close notifications to supervisors, officers and admins                                                                                                                            |

Legacy routes remain untouched; the lifecycle API lives alongside them.

## 2. Database (`migrations/009_attendance_lifecycle.sql`)

- **attendance_sessions**: `title`, `attendance_type`, `building_id`,
  `start_time`, `scheduled_close_time`, `attendance_date`, `expected_students`,
  `instructions`, `status` (`SCHEDULED|OPEN|CLOSED|FINALIZED|CANCELLED`),
  `opened_by/opened_at`, `closed_by/closed_at`, `reopened_by/reopened_at`,
  `reopen_reason`, `reopen_count`, `close_summary` JSONB, `created_by`,
  `cancelled_by/cancelled_at/cancel_reason`, `updated_at`.
  - Partial unique index `ux_att_sessions_open_building` — one OPEN session per
    building + attendance type.
  - Legacy statuses normalized on migration (`COMPLETED|CLOSED_FINAL → CLOSED`).
- **attendance_records**: `verified`, `verified_by`, `verified_at`, `updated_at`;
  status vocabulary normalized to `PRESENT|ABSENT|LATE|EXCUSED`. The existing
  `UNIQUE (session_id, student_id)` remains the duplicate guard.
- **attendance_session_officers**: assigned officers per session (unique
  session+user).
- **attendance_audit_log**: immutable lifecycle audit trail (action, actor,
  role, details JSONB, timestamp).

## 3. Lifecycle rules

```
SCHEDULED ──open──▶ OPEN ──close──▶ CLOSED ──finalize──▶ FINALIZED
     │                 │                 ▲
     │                 └── reopen ───────┘   (reopen: CLOSED|FINALIZED → OPEN)
     └── cancel ──▶ CANCELLED
```

- **Schedule** (ADMIN/DIRECTOR/SUPERVISOR): validates date/time/type, resolves
  building access for scoped roles, auto-fills expected students from active
  allocations in the building when not given.
- **Open** (ADMIN/DIRECTOR/SUPERVISOR/PROCTOR): building assignment verified;
  only SCHEDULED can open; past-dated sessions rejected; duplicate open blocked
  by transaction + partial unique index; records `opened_by/opened_at`; notifies
  supervisors, proctors and session officers; `status=OPEN`.
- **Record** (ADMIN/DIRECTOR/SUPERVISOR/PROCTOR/ATTENDANCE_OFFICER): only when
  OPEN; caller must be a session officer or building-assigned; one record per
  student+session (duplicate → 409; re-recording changes the existing record and
  audits the change); optional `verified` flag; statuses PRESENT/ABSENT/LATE/EXCUSED.
  Unrecorded students are **never** auto-marked absent.
- **Close** (ADMIN/DIRECTOR/SUPERVISOR/PROCTOR): single transaction locks the
  session and its records; summary (expected/present/absent/late/excused/
  unrecorded/unverified). If unrecorded > 0, requires `missingResolution`
  (`ABSENT` | `EXCUSED` | `OVERRIDE`); `OVERRIDE` requires admin role + explicit
  `override:true` + `overrideReason`. Applies resolution explicitly, stores
  `close_summary`, sets CLOSED, blocks further recording, notifies admins +
  supervisors, writes audit.
- **Reopen** (ADMIN/DIRECTOR only): requires `reason`; preserves original
  opened/closed history (never overwritten), increments `reopen_count`, writes
  audit; post-reopen modifications are audited.
- **Finalize** (ADMIN/DIRECTOR): CLOSED → FINALIZED (read-only archive).
- **Cancel** (ADMIN/DIRECTOR/SUPERVISOR): SCHEDULED → CANCELLED.

## 4. REST API (Swagger `/api/docs`)

All under `@Controller('attendance')`, JWT + `RolesGuard`.

| Method | Path                                                | Roles                                                    | Purpose                                                               |
| ------ | --------------------------------------------------- | -------------------------------------------------------- | --------------------------------------------------------------------- |
| POST   | `/attendance/sessions/schedule`                     | ADMIN, DIRECTOR, SUPERVISOR                              | schedule a session                                                    |
| PATCH  | `/attendance/sessions/:id/lifecycle`                | ADMIN, DIRECTOR, SUPERVISOR                              | update / cancel                                                       |
| POST   | `/attendance/sessions/:id/cancel`                   | ADMIN, DIRECTOR, SUPERVISOR                              | cancel scheduled                                                      |
| POST   | `/attendance/sessions/:id/open`                     | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                     | open                                                                  |
| GET    | `/attendance/sessions/:id/close-summary`            | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                     | preview summary                                                       |
| POST   | `/attendance/sessions/:id/close`                    | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                     | transactional close                                                   |
| POST   | `/attendance/sessions/:id/finalize`                 | ADMIN, DIRECTOR                                          | finalize                                                              |
| POST   | `/attendance/sessions/:id/reopen`                   | ADMIN, DIRECTOR                                          | reopen with reason                                                    |
| POST   | `/attendance/sessions/:id/records`                  | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR, ATTENDANCE_OFFICER | record attendance                                                     |
| PATCH  | `/attendance/sessions/:id/records/:recordId/verify` | same                                                     | verify / unverify                                                     |
| GET    | `/attendance/sessions/:id/details`                  | ADMIN..STUDENT (scoped)                                  | details + records + audit timeline                                    |
| GET    | `/attendance/sessions/history`                      | ADMIN..STUDENT (scoped)                                  | filter by from/to/buildingId/attendanceType/status/search, page/limit |
| GET    | `/attendance/sessions/active`                       | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                     | current open session                                                  |
| GET    | `/attendance/dashboard`                             | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                     | proctor dashboard                                                     |

Legacy routes preserved: `POST /attendance/sessions`, `POST /attendance/check-in`,
`POST /attendance/records`, `POST /attendance/sessions/:id/detect-absents`,
`GET /attendance/me`, `GET /attendance/report`.

## 5. Security / RBAC

- Students cannot open/close/schedule/record; they see only their building's
  history and their own sessions' details.
- Proctors/supervisors are restricted to buildings from
  `proctor_building_assignments` / `supervisor_building_assignments`
  (verified on every request — never trusted from the client).
- Only ADMIN/DIRECTOR may reopen or override.
- Every mutation writes to `attendance_audit_log` and the shared `audit_logs`.

## 6. Flutter (`lib/modules/attendance/lifecycle`)

- `attendance_lifecycle_controller.dart` — full API controller + models
  (session, record, audit entry, summary, dashboard).
- `attendance_lifecycle_widgets.dart` — status chips, stat cards, session tile,
  empty/error states, confirmation helper.
- Screens (9):
  `attendance_dashboard_view` (proctor dashboard),
  `attendance_scheduled_view`,
  `attendance_recording_view` (active session details + recording),
  `attendance_open_confirmation_view`,
  `attendance_close_confirmation_view` (policy resolution / override),
  `attendance_final_summary_view`,
  `attendance_history_view`,
  `attendance_session_details_view` (details + audit timeline),
  `attendance_audit_timeline_view`.
- `main.dart` registers `AttendanceLifecycleController` and routes the
  `attendance` module (and the side-menu tile + onboarding shortcut) to the new
  dashboard. Legacy `AttendanceController` views remain for compatibility.

## 7. Tests

Backend (`dorm-management-api`):

- `test/attendance-lifecycle.e2e-spec.ts` — 17 tests covering scheduling,
  opening, duplicate-open prevention, past-date block, cross-building block,
  recording + duplicate prevention, non-OPEN recording block, closing with
  policy resolution, override, reopen (reason + audit history), admin-only
  reopen, STUDENT RBAC block, concurrent close, history filters, proctor
  dashboard, open/close notifications, active session, cancel, unique constraint.

Flutter:

- `test/attendance_lifecycle_controller_test.dart` — 9 tests (dashboard,
  duplicate-open conflict, recording, close summary, close, reopen, details +
  audit timeline, history filters, schedule validation).

Commands:

```bash
cd dorm-management-api
npm run build
DATABASE_URL="$DATABASE_URL" npx vitest run --config ./vitest.config.e2e.ts test/attendance-lifecycle.e2e-spec.ts

cd ../dorm_mobile_app
flutter analyze
flutter test
```

## 8. Migration

```bash
psql "$DATABASE_URL" -f dorm-management-api/migrations/009_attendance_lifecycle.sql
```
