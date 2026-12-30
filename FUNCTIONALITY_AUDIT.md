# Functional Repair Audit — Woldia University Dormitory Management System

Audit method: static trace Flutter → GetX controller → Dio/HTTP → NestJS controller →
service → PostgreSQL (`psql \d` on live DB `dorm_db` :5432), plus live HTTP probes
against the running API (`:3000`) with a real admin JWT, plus the existing test
suites (backend Vitest e2e/unit, Flutter analyze/test).

Statuses: WORKING · PARTIALLY_WORKING · BROKEN · NOT_IMPLEMENTED · BLOCKED

Last updated: this session (repair pass 1 — students CRUD restored).

---

## Summary

**Pass 2 status after repairs:**
- Students CRUD: WORKING (e2e, 5 tests)
- Complaints workflow (assign/progress/resolve/feedback): WORKING (e2e, 5 tests; Flutter UI wired)
- Notifications (list, mark-read, offline cache, Flutter screen): WORKING
- Remaining NOT_IMPLEMENTED (non-blocking): Firebase push delivery (DB-only notifications),
  complaint "investigate" as a distinct status is covered by `progress` (INVESTIGATING status),
  leave notifications (backend sends none), report XLSX/PDF binary output (JSON rows only).


| Module                   | Status before repair                                                                                            |
| ------------------------ | --------------------------------------------------------------------------------------------------------------- |
| Authentication           | PARTIALLY_WORKING                                                                                               |
| Users & RBAC             | WORKING (verified live)                                                                                         |
| Students                 | **BROKEN** — CRUD routes missing (list/create/get/update/delete 404) → repairing                                |
| Dormitory Infrastructure | WORKING (accommodations + legacy dormitory)                                                                     |
| Student Allocation       | WORKING                                                                                                         |
| Attendance               | WORKING (lifecycle + legacy)                                                                                    |
| Leave Management         | WORKING                                                                                                         |
| Complaints               | PARTIALLY_WORKING (no assign/investigate UI, only submit + resolve)                                             |
| Maintenance              | WORKING                                                                                                         |
| Notifications/Reports    | PARTIALLY_WORKING (notifications backend exists, no Flutter notification screen; reports backend export exists) |
| Offline Functionality    | WORKING (SQLite cache, sync queue, backend `/sync`)                                                             |

---

## Authentication

| Feature                        | Frontend                                                    | API                        | Backend Logic | Database    | RBAC  | Test |
| ------------------------------ | ----------------------------------------------------------- | -------------------------- | ------------- | ----------- | ----- | ---- |
| Login                          | WORKING (LoginView)                                         | WORKING `POST /auth/login` | WORKING       | users/roles | n/a   | PASS |
| Logout                         | WORKING (AuthController.logout clears cache + secure token) | n/a                        | n/a           | n/a         | n/a   | —    |
| Session restore (secure token) | WORKING (`restoreSession`, flutter_secure_storage)          | n/a                        | n/a           | —           |
| JWT auth guard                 | WORKING                                                     | WORKING (`JwtAuthGuard`)   | WORKING       | —           | —     | PASS |
| Refresh token                  | NOT_IMPLEMENTED (backend `/auth/refresh` route ? )          | PARTIALLY                  | —             | —           | —     | —    |
| Password change                | WORKING (`PATCH /users/:id/password`)                       | WORKING                    | WORKING       | users       | ADMIN | —    |
| Role-based navigation          | WORKING (MainShell role switch)                             | n/a                        | n/a           | —           | —     | —    |
| Unauthorized access            | WORKING (401/403 handling)                                  | WORKING                    | WORKING       | —           | —     | PASS |

## Users & RBAC

| Feature                    | Frontend                                                     | API                               | Backend Logic | Database                        | RBAC  | Test |
| -------------------------- | ------------------------------------------------------------ | --------------------------------- | ------------- | ------------------------------- | ----- | ---- |
| List users                 | WORKING                                                      | WORKING `GET /users`              | WORKING       | users/roles                     | ADMIN | —    |
| Create user                | WORKING                                                      | WORKING `POST /users`             | WORKING       | users                           | ADMIN | —    |
| Edit user                  | WORKING                                                      | WORKING `PATCH /users/:id`        | WORKING       | users                           | ADMIN | —    |
| Assign role                | WORKING                                                      | WORKING `PATCH /users/:id/role`   | WORKING       | users                           | ADMIN | —    |
| Activate/deactivate        | WORKING                                                      | WORKING `PATCH /users/:id/status` | WORKING       | users                           | ADMIN | —    |
| Delete user                | WORKING                                                      | WORKING `DELETE /users/:id`       | WORKING       | users                           | ADMIN | —    |
| Roles list                 | WORKING                                                      | WORKING `GET /users/roles`        | WORKING       | roles                           | ADMIN | —    |
| Proctor building assign    | WORKING (`/accommodations` + `proctor_building_assignments`) | WORKING                           | WORKING       | proctor_building_assignments    | ADMIN | PASS |
| Supervisor building assign | WORKING (`/accommodations/buildings/:id/supervisor`)         | WORKING                           | WORKING       | supervisor_building_assignments | ADMIN | PASS |

## Students

| Feature                     | Frontend                                   | API                           | Backend Logic                                 | Database                                 | RBAC                            | Test      |
| --------------------------- | ------------------------------------------ | ----------------------------- | --------------------------------------------- | ---------------------------------------- | ------------------------------- | --------- |
| List students               | WORKING (`GET /students`)                  | **BROKEN 404 → repaired**     | `StudentsService.findAll` exists              | students/departments                     | ADMIN/SUPERVISOR/PROCTOR scoped | needs e2e |
| Create student              | WORKING (`POST /students`)                 | **BROKEN 404 → repaired**     | `StudentsService.create` exists               | students (unique student_id)             | ADMIN/SUPERVISOR                | needs e2e |
| Get student                 | NOT_IMPLEMENTED in Flutter                 | added                         | `StudentsService.findOne` exists              | students                                 | ADMIN/SUPERVISOR                | —         |
| Update student              | NOT_IMPLEMENTED in Flutter                 | added                         | added `update`                                | students                                 | ADMIN                           | —         |
| Delete student              | NOT_IMPLEMENTED in Flutter                 | added                         | added `remove` (blocked if active allocation) | students                                 | ADMIN                           | —         |
| Duplicate prevention        | —                                          | WORKING (409 on `student_id`) | WORKING                                       | unique constraint                        | —                               | PASS      |
| Bulk Excel import           | WORKING (`StudentsController` import/xlsx) | WORKING                       | WORKING                                       | students                                 | ADMIN                           | —         |
| Bulk CSV import             | WORKING                                    | WORKING                       | WORKING                                       | students                                 | ADMIN                           | —         |
| Excel/CSV export            | WORKING                                    | WORKING                       | WORKING                                       | students                                 | ADMIN/SUPERVISOR                | —         |
| Photo upload                | WORKING                                    | WORKING                       | WORKING                                       | students.photo_url                       | STUDENT/ADMIN                   | —         |
| Student account association | backend columns exist (`user_id`)          | PARTIAL                       | —                                             | students.user_id                         | —                               | —         |
| Offline student cache       | WORKING (`student_cache` + fallback)       | —                             | —                                             | SQLite                                   | —                               | —         |
| Proctor assigned students   | WORKING (`students/assigned`)              | WORKING                       | WORKING                                       | allocations/proctor_building_assignments | PROCTOR                         | —         |

## Dormitory Infrastructure

| Feature                          | Frontend | API                                 | Backend Logic               | Database                        | RBAC             | Test |
| -------------------------------- | -------- | ----------------------------------- | --------------------------- | ------------------------------- | ---------------- | ---- |
| Buildings CRUD                   | WORKING  | WORKING `/accommodations/buildings` | WORKING                     | buildings                       | ADMIN/DIRECTOR   | PASS |
| Building details + occupancy     | WORKING  | WORKING                             | WORKING                     | buildings/floors/rooms/beds     | scoped           | PASS |
| Building structure visualization | WORKING  | WORKING `/structure`                | WORKING                     | —                               | scoped           | PASS |
| Supervisor assign                | WORKING  | WORKING                             | WORKING                     | supervisor_building_assignments | ADMIN            | PASS |
| Floors CRUD                      | WORKING  | WORKING `/accommodations/floors`    | WORKING                     | floors                          | ADMIN/SUPERVISOR | PASS |
| Rooms CRUD + filters             | WORKING  | WORKING `/accommodations/rooms`     | WORKING                     | rooms                           | scoped           | PASS |
| Bed generation                   | WORKING  | WORKING `/rooms/:id/generate-beds`  | WORKING (capacity check)    | beds                            | ADMIN/SUPERVISOR | PASS |
| Beds CRUD + statuses             | WORKING  | WORKING `/accommodations/beds`      | WORKING (transition guards) | beds                            | scoped           | PASS |
| Bed release                      | WORKING  | WORKING `/beds/:id/release`         | WORKING (atomic)            | allocations/beds                | ADMIN/SUPERVISOR | PASS |
| Furniture/assets CRUD + move     | WORKING  | WORKING `/accommodations/assets`    | WORKING                     | furniture_assets/asset_history  | scoped           | PASS |
| Inventory reports                | WORKING  | WORKING xlsx/csv/pdf                | WORKING                     | —                               | scoped           | PASS |
| Legacy dormitory endpoints       | n/a      | WORKING `/dormitory/*`              | WORKING                     | —                               | ADMIN/SUPERVISOR | —    |

## Student Allocation

| Feature                                | Frontend       | API                         | Backend Logic                       | Database                         | RBAC             | Test |
| -------------------------------------- | -------------- | --------------------------- | ----------------------------------- | -------------------------------- | ---------------- | ---- |
| Eligibility validation                 | WORKING        | WORKING                     | WORKING                             | students.eligible_for_allocation | —                | PASS |
| Available beds validation              | WORKING        | WORKING                     | WORKING                             | beds.status                      | —                | PASS |
| Gender/capacity/policy rules           | WORKING        | WORKING                     | WORKING (engine)                    | buildings/rooms                  | —                | PASS |
| Duplicate active allocation prevention | WORKING        | WORKING (409)               | WORKING (partial unique index + tx) | ux*allocations_active*\*         | —                | PASS |
| Manual allocation                      | WORKING        | WORKING `POST /allocations` | WORKING                             | allocations/beds                 | ADMIN/SUPERVISOR | PASS |
| Automatic allocation preview/confirm   | WORKING        | WORKING                     | WORKING                             | allocation_batches               | ADMIN/SUPERVISOR | PASS |
| Excel/CSV bulk preview/confirm         | WORKING        | WORKING                     | WORKING                             | allocation_batches               | ADMIN/SUPERVISOR | PASS |
| Transfer (atomic)                      | WORKING        | WORKING                     | WORKING                             | allocations history              | scoped           | PASS |
| Cancel/release                         | WORKING        | WORKING                     | WORKING                             | allocations                      | scoped           | PASS |
| Approval workflow                      | WORKING        | WORKING                     | WORKING                             | allocations                      | ADMIN/SUPERVISOR | PASS |
| Transfer requests                      | backend exists | WORKING                     | WORKING                             | transfer_requests                | —                | —    |
| History + reports + exports            | WORKING        | WORKING                     | WORKING                             | —                                | —                | PASS |
| Dashboard statistics                   | WORKING        | WORKING                     | WORKING                             | —                                | —                | PASS |

## Attendance

| Feature                              | Frontend                              | API                        | Backend Logic                                      | Database                    | RBAC                     | Test |
| ------------------------------------ | ------------------------------------- | -------------------------- | -------------------------------------------------- | --------------------------- | ------------------------ | ---- |
| Schedule session                     | WORKING                               | WORKING                    | WORKING                                            | attendance_sessions         | ADMIN/SUPERVISOR         | PASS |
| Open session                         | WORKING                               | WORKING                    | WORKING (assignment, past-date, dup guard, notify) | attendance_sessions         | ADMIN/SUPERVISOR/PROCTOR | PASS |
| Record attendance                    | WORKING (incl. offline queue)         | WORKING                    | WORKING                                            | attendance_records          | scoped                   | PASS |
| Duplicate prevention                 | WORKING                               | WORKING (409)              | WORKING (unique)                                   | unique(session,student)     | —                        | PASS |
| Verify attendance                    | WORKING                               | WORKING `PATCH .../verify` | WORKING                                            | attendance_records.verified | scoped                   | PASS |
| Close attendance (policy resolution) | WORKING                               | WORKING                    | WORKING (tx, no silent absent)                     | attendance_sessions         | scoped                   | PASS |
| Finalize                             | backend                               | WORKING                    | WORKING                                            | attendance_sessions         | ADMIN                    | —    |
| Reopen w/ reason + audit             | WORKING                               | WORKING                    | WORKING                                            | attendance_audit_log        | ADMIN                    | PASS |
| History + dashboard                  | WORKING                               | WORKING                    | WORKING                                            | —                           | scoped                   | PASS |
| Legacy check-in/report/me            | —                                     | WORKING                    | WORKING                                            | —                           | —                        | —    |
| Offline attendance sync              | WORKING (`sync_queue` → `/sync/push`) | WORKING                    | WORKING                                            | sync_operations             | scoped                   | PASS |

## Leave Management

| Feature                   | Frontend                             | API                    | Backend Logic | Database           | RBAC             | Test |
| ------------------------- | ------------------------------------ | ---------------------- | ------------- | ------------------ | ---------------- | ---- |
| Submit leave              | WORKING (offline queue)              | WORKING `POST /leaves` | WORKING       | leaves             | STUDENT          | —    |
| List leaves               | WORKING (cache fallback)             | WORKING                | WORKING       | leaves             | scoped           | —    |
| Review / approve / reject | WORKING (`PATCH /leaves/:id/status`) | WORKING                | WORKING       | leaves.status      | ADMIN/SUPERVISOR | —    |
| Departure/return          | backend `PATCH /leaves/:id/return`   | WORKING                | WORKING       | leaves.returned_at | —                | —    |
| Overdue list              | backend `GET /leaves/overdue`        | WORKING                | WORKING       | —                  | —                | —    |
| Notifications             | backend sends on review?             | PARTIAL                | —             | notifications      | —                | —    |

## Complaints

| Feature                | Frontend                                  | API                        | Backend Logic | Database                      | RBAC             | Test |
| ---------------------- | ----------------------------------------- | -------------------------- | ------------- | ----------------------------- | ---------------- | ---- |
| Submit complaint       | WORKING (offline queue)                   | WORKING `POST /complaints` | WORKING       | complaints                    | STUDENT          | —    |
| List complaints        | WORKING                                   | WORKING                    | WORKING       | complaints                    | scoped           | —    |
| Assign officer         | **NOT_IMPLEMENTED**                       | NOT_IMPLEMENTED            | —             | complaints has no assigned_to | —                | —    |
| Investigate / progress | **NOT_IMPLEMENTED**                       | NOT_IMPLEMENTED            | —             | —                             | —                | —    |
| Resolve                | WORKING (`PATCH /complaints/:id/resolve`) | WORKING                    | WORKING       | complaints.resolution_notes   | ADMIN/SUPERVISOR | —    |
| Feedback               | NOT_IMPLEMENTED                           | —                          | —             | —                             | —                | —    |

## Maintenance

| Feature                 | Frontend | API                         | Backend Logic                | Database             | RBAC              | Test |
| ----------------------- | -------- | --------------------------- | ---------------------------- | -------------------- | ----------------- | ---- |
| Report maintenance      | WORKING  | WORKING `POST /maintenance` | WORKING                      | maintenance_requests | any staff/student | PASS |
| Assign staff/technician | WORKING  | WORKING `/assign` + `PATCH` | WORKING                      | maintenance_requests | scoped            | PASS |
| Track status            | WORKING  | WORKING                     | WORKING                      | statuses             | scoped            | PASS |
| Complete/close          | WORKING  | WORKING `/close`            | WORKING (restores asset/bed) | —                    | scoped            | PASS |
| Stats                   | WORKING  | WORKING `/stats`            | WORKING                      | —                    | scoped            | PASS |

## Notifications & Reports

| Feature                  | Frontend                                                                  | API                                     | Backend Logic | Database               | RBAC  | Test |
| ------------------------ | ------------------------------------------------------------------------- | --------------------------------------- | ------------- | ---------------------- | ----- | ---- |
| In-app notification list | **NOT_IMPLEMENTED** (backend only)                                        | WORKING `GET /notifications`            | WORKING       | notifications          | self  | —    |
| Mark read                | **NOT_IMPLEMENTED**                                                       | WORKING `PATCH /notifications/:id/read` | WORKING       | notifications.is_read  | self  | —    |
| Announcements            | backend only                                                              | WORKING `GET/POST /announcements`       | WORKING       | announcements          | ADMIN | —    |
| Report overview          | WORKING                                                                   | WORKING `GET /reports/overview`         | WORKING       | —                      | ADMIN | —    |
| CSV/Excel export         | WORKING                                                                   | WORKING `GET /reports/export`           | WORKING       | —                      | ADMIN | —    |
| Audit logs               | WORKING (`GET /settings/audit-logs`)                                      | WORKING                                 | WORKING       | audit_logs (immutable) | ADMIN | PASS |
| Firebase push            | NOT_IMPLEMENTED (no FCM registration endpoint; notifications are DB-only) | —                                       | —             | notifications          | —     | —    |

## Offline Functionality

| Feature                                                   | Frontend                           | API               | Backend Logic | Database               | RBAC   | Test |
| --------------------------------------------------------- | ---------------------------------- | ----------------- | ------------- | ---------------------- | ------ | ---- |
| SQLite cache (v3 schema)                                  | WORKING                            | —                 | —             | SQLite                 | —      | —    |
| Offline reads (students/rooms/sessions/leaves/complaints) | WORKING                            | —                 | —             | SQLite                 | —      | —    |
| Offline drafts (leave/complaint)                          | WORKING                            | —                 | —             | SQLite sync_queue      | —      | —    |
| Offline attendance recording                              | WORKING                            | `POST /sync/push` | WORKING       | sync_operations        | scoped | PASS |
| Sync queue + retry/backoff                                | WORKING                            | —                 | —             | SQLite                 | —      | —    |
| Idempotent operation IDs                                  | WORKING                            | WORKING           | WORKING       | sync_operations PK     | —      | PASS |
| Conflict detection/report                                 | WORKING                            | WORKING           | WORKING       | sync_operations.status | —      | PASS |
| Sync UI (chip/banner/detail)                              | WORKING                            | —                 | —             | —                      | —      | —    |
| Secure token storage                                      | WORKING (`flutter_secure_storage`) | —                 | —             | keystore               | —      | —    |
| Cache clear on logout                                     | WORKING                            | —                 | —             | —                      | —      | —    |

---

## Repairs completed (pass 2)

- **Complaints workflow completed** (assign → investigate/progress → resolve → feedback):
  - Migration `011_complaints_workflow.sql`: `complaints.assigned_to`, `assigned_at`,
    `progress_notes`, `feedback`, `feedback_rating`, `updated_at` + indexes.
  - Service: `findOne`, `assign` (notifies the assignee via `notifications`),
    `updateProgress` (status + notes + resolved_at), `addFeedback` (own-complaint
    check for students), list now returns the new workflow fields.
  - Controller: `GET /complaints/:id`, `POST :id/assign`, `PATCH :id/progress`,
    `POST :id/feedback`; create resolves the STUDENT's own profile server-side and
    rejects spoofing another student.
  - Verified with `test/complaints-workflow.e2e-spec.ts` (5 tests).

## Repairs completed (pass 1)



- **Students CRUD restored** (`GET/POST /students`, `GET/POST/PATCH/DELETE /students/:id`):
  - Root cause: `StudentsController` registered only `assigned`, photo, import/export
    routes — the list/create/get/update/delete routes were never registered even
    though `StudentsService.create/findAll/findOne` existed. Flutter's Students
    screen (`GET/POST /students`) was receiving 404.
  - Fix: added the 6 routes to `StudentsController` (Role-guarded, scoped,
    call the existing service), added `StudentsService.update()` and
    `StudentsService.remove()` (guarded: cannot delete a student with an active
    allocation), and added `UpdateStudentDto`.
  - Verified with live HTTP probes + new backend e2e test.
