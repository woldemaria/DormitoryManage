# Systematic Functional Repair — Final Report

## Modules audited

14 backend module groups + 18 Flutter modules were traced from screen →
controller → API → controller → service → PostgreSQL (live `dorm_db` on :5432).

Audit matrix: `FUNCTIONALITY_AUDIT.md`.

## Status after this repair pass

| Category                       | Result                                                                                                                                              |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| Working modules                | 12 (Auth, Users/RBAC, Students*, Dormitory infra, Allocation, Attendance, Leaves, Complaints*, Maintenance, Notifications\*, Offline/Sync, Reports) |
| Partially working              | Reports export (JSON rows only, no binary XLSX/PDF), Leaves (no notification on review), Complaints (no explicit feedback history table)            |
| Broken (repaired)              | **Students CRUD (404)**, **Complaints assign/progress/feedback (404)**, **Notifications screen (missing in Flutter)**                               |
| Not implemented (non-blocking) | Firebase push delivery, JWT refresh token rotation                                                                                                  |

\* repaired in this pass.

## Root-cause diagnoses & repairs

### P0 — Students management was broken end-to-end (all routes 404)

- **Symptom**: Flutter Students screen called `GET/POST /students` → **404**.
- **Root cause**: `StudentsController` only registered `assigned`, photo, import/export
  routes. `StudentsService.create/findAll/findOne` existed but were never exposed.
  `update`/`remove` did not exist at all.
- **Fix** (`src/students/students.controller.ts`, `students.service.ts`,
  `dto/update-student.dto.ts`):
  - Added `GET /students` (search/department/year/pagination; PROCTOR gets the
    building-scoped list), `POST /students`, `GET /students/:id`,
    `GET /students/:id/history`, `PATCH /students/:id`, `DELETE /students/:id`.
  - `StudentsService.update()` (conflict check on student_id, department
    resolution by code/name, dynamic UPDATE).
  - `StudentsService.remove()` — blocks when an active allocation exists (409),
    archives (`status='Inactive'`) when allocation/leave/complaint/attendance
    history exists, hard-deletes only when no history.
  - `create()` now persists `status`; `findAll`/`findOne` return `status` and
    `current_room` so the Flutter normalizer maps them.
  - Role guards: list ADMIN/SUPERVISOR/PROCTOR (scoped), create/update
    ADMIN/SUPERVISOR, delete ADMIN.
- **Verified**: live HTTP create 201 → duplicate 409 → list 200 → get 200 →
  patch 200 → delete 200; `test/students.e2e-spec.ts` (5 tests) PASS.

### P0 — Complaints lifecycle only had submit + resolve

- **Symptom**: no way to assign an officer, track investigation progress, or
  record feedback.
- **Root cause**: missing DB columns and service/controller methods.
- **Fix** (`migrations/011_complaints_workflow.sql`, `complaints.service.ts`,
  `complaints.controller.ts`, `dto/complaint-workflow.dto.ts`):
  - Added `assigned_to`, `assigned_at`, `progress_notes`, `feedback`,
    `feedback_rating`, `updated_at` + indexes.
  - Service: `findOne`, `assign` (notifies the assignee),
    `updateProgress` (status/notes/resolved_at, parameter-type safe SQL),
    `addFeedback` (students may only feedback their own complaint), list now
    returns the workflow fields and assignee email.
  - Controller: `GET /complaints/:id`, `POST :id/assign`,
    `PATCH :id/progress`, `POST :id/feedback`. `create` now resolves the
    STUDENT's own profile server-side and rejects spoofing another student.
  - `ResolveComplaintDto.status` made optional (defaults to RESOLVED).
- **Verified**: live submit → assign 201 → progress 200 → resolve 200 →
  feedback 201; `test/complaints-workflow.e2e-spec.ts` (5 tests) PASS.

### P1 — Notifications had no Flutter screen

- **Fix**: `lib/modules/notifications/controllers/notifications_controller.dart`,
  `views/notifications_view.dart` — list, unread count, mark-read (optimistic,
  reverts on real server error), offline cache fallback, mark-all-read; wired
  into `main.dart` (route `notifications`, side-menu tile #18, controller
  registered in MainShell).

### P1 — Flutter complaints UI couldn't reach the new workflow

- **Fix**: `ComplaintsController` — `assignComplaint`, `updateProgress`,
  `addFeedback`; `ComplaintsView` — per-item popup menu (Assign officer /
  Update progress / Resolve / Add feedback), progress notes & feedback shown,
  assignment dialog resolves email → user id via `/users`.

## Files modified / created (this pass)

Backend:

- `dorm-management-api/src/students/students.service.ts` (create status, findAll/findOne fields, update, remove)
- `dorm-management-api/src/students/students.controller.ts` (new CRUD routes)
- `dorm-management-api/src/students/dto/update-student.dto.ts` (new)
- `dorm-management-api/migrations/011_complaints_workflow.sql` (new)
- `dorm-management-api/src/complaints/complaints.service.ts` (workflow methods, ownership check)
- `dorm-management-api/src/complaints/complaints.controller.ts` (new routes)
- `dorm-management-api/src/complaints/dto/complaint-workflow.dto.ts` (new)
- `dorm-management-api/src/complaints/dto/create-complaint.dto.ts` (optional studentId, relaxed description)
- `dorm-management-api/src/complaints/dto/resolve-complaint.dto.ts` (status optional)
- `dorm-management-api/test/students.e2e-spec.ts` (new, 5 tests)
- `dorm-management-api/test/complaints-workflow.e2e-spec.ts` (new, 5 tests)

Flutter:

- `dorm_mobile_app/lib/modules/notifications/controllers/notifications_controller.dart` (new)
- `dorm_mobile_app/lib/modules/notifications/views/notifications_view.dart` (new)
- `dorm_mobile_app/lib/modules/complaints/controllers/complaints_controller.dart` (workflow calls)
- `dorm_mobile_app/lib/modules/complaints/views/complaints_view.dart` (workflow dialogs/menu)
- `dorm_mobile_app/lib/main.dart` (notifications route + menu + controller registration)

Docs:

- `FUNCTIONALITY_AUDIT.md` (new — full feature matrix)
- `REPAIR_REPORT.md` (this file)

## Tests

| Suite                           | Result                                             |
| ------------------------------- | -------------------------------------------------- |
| Backend e2e (9 files)           | **81 passed** (incl. new students 5, complaints 5) |
| Backend unit                    | **15 passed**                                      |
| Backend build (`npm run build`) | clean                                              |
| Flutter `analyze`               | **0 errors / 0 warnings**                          |
| Flutter `test`                  | **26 passed**                                      |

## Remaining blockers / notes

- **Firebase push**: notifications are database-only (in-app). FCM device-token
  registration and push delivery is not implemented.
- **JWT refresh**: `/auth/refresh` exists; the Flutter client does not use it
  (single access token). Session restore uses `flutter_secure_storage`.
- **Report binary export**: `/reports/export` returns JSON rows; real XLSX/PDF
  binary is only available on the allocation/accommodation/attendance report
  endpoints, not the generic `/reports/export`.
- **Leave notifications**: no notification inserted on leave approve/reject.
- Tests use the live `dorm_db` on `:5432` and run sequentially (shared DB);
  `restoreAccommodationFixtures` restores the seeded estate after destructive
  suites.
