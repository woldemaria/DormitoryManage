# Smart Student Dormitory Allocation System

Complete, database-backed allocation system integrated into the existing
Dormitory Management System (NestJS + PostgreSQL + Flutter/GetX).

---

## 1. Architecture overview

```
Backend (dorm-management-api/src/allocations)
  allocation-policy.types.ts      policy + engine data types, safe defaults
  allocation-policy.engine.ts     deterministic allocation engine (pure, unit-testable)
  allocation-import.service.ts    Excel/CSV parsing, validation, preview/confirm
  allocation-report.service.ts    templates, batch reports, 10 dataset reports (XLSX/CSV/PDF)
  allocation-stats.service.ts     dashboard statistics from the database
  allocations.service.ts          manual allocation, approvals, transfers, history, availability
  auto-allocate.service.ts        roster-wide automatic allocation + batch confirmation
  allocations.controller.ts       REST API (Swagger documented)
  dto/*.ts                        request DTOs

Migration
  migrations/007_allocation_system.sql

Flutter (dorm_mobile_app/lib/modules/allocation)
  controllers/allocation_management_controller.dart   all API calls + state
  controllers/allocation_controller.dart              dashboard summary (real data)
  views/allocation_dashboard_view.dart                stats dashboard
  views/allocation_student_list_view.dart             paginated/filtered list
  views/auto_allocation_view.dart                     auto engine preview + confirm
  views/allocation_import_view.dart                   Excel/CSV import workflow
  views/manual_allocation_view.dart                   manual building→floor→room→bed
  views/allocation_details_view.dart                  profile, current + history
  views/student_transfer_view.dart                    atomic transfer
  views/room_bed_availability_view.dart               live availability
  views/allocation_history_view.dart                  allocation / transfer history
  views/allocation_reports_view.dart                  reports (XLSX/CSV/PDF)
  views/allocation_settings_view.dart                 policy configuration
  views/allocation_home_view.dart                     module entry (9 screens)
  views/allocation_view.dart                          legacy route → module home
  widgets/allocation_widgets.dart                     shared UI widgets
```

## 2. Database changes (migration 007)

| Table                     | Change                                                                                                                                                                        |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `allocations`             | `source`, `created_by`, `approved_by/at`, `rejected_by/at + rejection_reason`, `cancelled_by + cancel_reason`, `updated_at`; indexes on student/bed/year/status/source        |
| `students`                | `eligible_for_allocation`, `eligible_for_allocation_reason`, `accessibility_required`, `has_disability`, `special_accommodation`, `is_returning_student`, `preferences JSONB` |
| `buildings`               | `is_active`, `is_accessible`, `min/max_year_of_study`, `department_restriction`, `academic_year_restriction`                                                                  |
| `rooms`                   | `is_active`, `is_accessible`, `gender_restriction`, `min/max_year_of_study`, `department_restriction`, `special_needs`, `priority`                                            |
| `beds`                    | `is_accessible`, `notes`                                                                                                                                                      |
| `allocation_batches`      | server-side preview/confirm batches (payload + summary JSONB)                                                                                                                 |
| `transfer_requests`       | student-initiated transfer workflow                                                                                                                                           |
| `audit_logs`              | trigger makes rows immutable (UPDATE/DELETE raises an error)                                                                                                                  |
| `v_allocation_statistics` | statistics helper view                                                                                                                                                        |

Existing constraint `ux_allocations_active_bed` / `ux_allocations_active_student`
(partial unique indexes, migration 003) guarantee a student or bed can never have
two ACTIVE allocations. Every write path also locks the bed row (`FOR UPDATE OF bd`)
and revalidates inside the transaction.

## 3. Allocation engine rules

All rules are configurable through `PUT /allocations/settings/policy` (stored in
`system_settings` under `allocation_policy`), defaults in
`DEFAULT_ALLOCATION_POLICY`:

- only registered + eligible students (`eligible_for_allocation`)
- one active allocation per student (DB unique index + transaction check)
- available beds only (occupied/reserved/maintenance rejected)
- inactive buildings/rooms rejected
- gender restrictions (building or room)
- year-of-study and academic-year restrictions
- department restrictions
- accessibility requirement → accessible bed/room/building
- special accommodation matching
- room capacity never exceeded (counts occupied + reserved + PENDING allocations)
- deterministic ordering (`BUILDING_CODE_ASC` or `PRIORITY_DESC`) with room packing

**Priority scoring** (configurable weights, higher first, deterministic tie-break
by Student ID):

| Key                     | Default weight | Matches                                                         |
| ----------------------- | -------------- | --------------------------------------------------------------- |
| `ACCESSIBILITY`         | 100            | accessibility/disability requirement                            |
| `SPECIAL_ACCOMMODATION` | 80             | non-empty special accommodation                                 |
| `SENIORITY`             | 50             | scaled by year of study (bounded, never outranks accessibility) |
| `RETURNING_STUDENT`     | 30             | returning flag                                                  |
| `DEPARTMENT`            | 20             | department present (institution-defined weighting)              |
| `OTHER`                 | 10             | custom category                                                 |

Each preview row explains: eligibility, priority score, chosen building/room/bed,
reason string, and rejection reason when not allocated.

## 4. REST API (Swagger at `/api/docs`)

All routes are prefixed `/allocations`, guarded by JWT and role guards.

### Allocation operations

| Method | Path                                       | Roles                                | Purpose                              |
| ------ | ------------------------------------------ | ------------------------------------ | ------------------------------------ |
| POST   | `/allocations`                             | ADMIN, DIRECTOR, SUPERVISOR          | manual allocation to a bed           |
| POST   | `/allocations/request`                     | ADMIN, DIRECTOR, SUPERVISOR          | request (PENDING, reserves bed)      |
| POST   | `/allocations/:id/approve`                 | ADMIN, DIRECTOR, SUPERVISOR          | approve request → ACTIVE             |
| POST   | `/allocations/:id/reject`                  | ADMIN, DIRECTOR, SUPERVISOR          | reject request → REJECTED, frees bed |
| POST   | `/allocations/:id/cancel`                  | ADMIN, DIRECTOR, SUPERVISOR          | cancel active/pending, frees bed     |
| POST   | `/allocations/transfer`                    | ADMIN, DIRECTOR, SUPERVISOR          | atomic transfer (history preserved)  |
| GET    | `/allocations/pending-approvals`           | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR | approval queue                       |
| GET    | `/allocations/students/:studentId/history` | ADMIN, SUPERVISOR, STUDENT (own)     | per-student history                  |

### Automatic & bulk allocation

| Method | Path                                             | Roles                       | Purpose                              |
| ------ | ------------------------------------------------ | --------------------------- | ------------------------------------ |
| POST   | `/allocations/auto-allocate/preview`             | ADMIN, DIRECTOR, SUPERVISOR | plan for all registered students     |
| POST   | `/allocations/auto-allocate/confirm`             | ADMIN, DIRECTOR, SUPERVISOR | commit plan `{ batchId }`            |
| POST   | `/allocations/auto-allocate/preview/xlsx\|csv`   | ADMIN, DIRECTOR, SUPERVISOR | preview an uploaded file             |
| POST   | `/allocations/auto-allocate/xlsx\|csv`           | ADMIN, DIRECTOR, SUPERVISOR | legacy preview+commit                |
| GET    | `/allocations/auto-allocate/report/xlsx\|csv`    | ADMIN, DIRECTOR, SUPERVISOR | batch result report                  |
| POST   | `/allocations/import/preview/xlsx\|csv`          | ADMIN, DIRECTOR, SUPERVISOR | upload → validation report → preview |
| POST   | `/allocations/import/confirm`                    | ADMIN, DIRECTOR, SUPERVISOR | commit preview atomically            |
| GET    | `/allocations/import/template/xlsx\|csv`         | ADMIN, DIRECTOR, SUPERVISOR | official template                    |
| GET    | `/allocations/batches/:batchId`                  | ADMIN, DIRECTOR, SUPERVISOR | batch details                        |
| GET    | `/allocations/batches/:batchId/report/xlsx\|csv` | ADMIN, DIRECTOR, SUPERVISOR | result report                        |
| POST   | `/allocations/import`                            | ADMIN, DIRECTOR, SUPERVISOR | legacy JSON bulk import              |

### Lists, availability, dashboard

| Method | Path                                                 | Roles                                                                                                                                |
| ------ | ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| GET    | `/allocations/student-list`                          | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR (search, departmentId, gender, yearOfStudy, status, buildingId, page, limit, sortBy, sortOrder) |
| GET    | `/allocations/student-detail/:studentId`             | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR, STUDENT                                                                                        |
| GET    | `/allocations/stats/dashboard` (alias `/statistics`) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| GET    | `/allocations/summary`                               | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| GET    | `/allocations/eligible-students`                     | ADMIN, DIRECTOR, SUPERVISOR                                                                                                          |
| GET    | `/allocations/eligibility?studentId=CODE`            | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| PATCH  | `/allocations/students/:studentId/eligibility`       | ADMIN, DIRECTOR                                                                                                                      |
| GET    | `/allocations/available/buildings`                   | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| GET    | `/allocations/available/floors?buildingId=`          | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| GET    | `/allocations/available/rooms?buildingId=&floorId=`  | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| GET    | `/allocations/available/beds?roomId=`                | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                                                                                                 |
| GET    | `/allocations/me`                                    | STUDENT, ADMIN, SUPERVISOR                                                                                                           |

### Transfer requests

| Method | Path                                         | Roles                                               |
| ------ | -------------------------------------------- | --------------------------------------------------- |
| POST   | `/allocations/transfer-requests`             | STUDENT, ADMIN, DIRECTOR, SUPERVISOR, PROCTOR       |
| GET    | `/allocations/transfer-requests`             | STUDENT (own), ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| POST   | `/allocations/transfer-requests/:id/approve` | ADMIN, DIRECTOR, SUPERVISOR                         |
| POST   | `/allocations/transfer-requests/:id/reject`  | ADMIN, DIRECTOR, SUPERVISOR                         |

### Settings & reports

| Method  | Path                                        | Roles                                  |
| ------- | ------------------------------------------- | -------------------------------------- |
| GET/PUT | `/allocations/settings/policy`              | GET all staff · PUT ADMIN, DIRECTOR    |
| GET     | `/allocations/reports/:type`                | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR   |
| GET     | `/allocations/reports/:type/xlsx\|csv\|pdf` | same                                   |
| GET     | `/allocations/report-types`                 | same                                   |
| GET     | `/allocations/audit`                        | ADMIN, DIRECTOR                        |
| GET     | `/allocations/export/xlsx\|csv`             | ADMIN, SUPERVISOR, STUDENT (own scope) |

Report types: `allocated-students`, `unallocated-students`,
`building-occupancy`, `room-occupancy`, `available-beds`,
`gender-distribution`, `department-distribution`, `allocation-history`,
`transfer-history`, `failed-allocations`. Filters: `academicYearId`,
`buildingId`, `departmentId`, `gender`, `yearOfStudy`, `from`, `to`.

## 5. Excel/CSV import workflow

1. `GET /allocations/import/template/xlsx|csv` — official template
   (Student ID, Full Name, Gender, Department, Faculty, Academic Year,
   Special Accommodation, Preferred Building, Preferred Room).
2. `POST /allocations/import/preview/xlsx|csv` (multipart field `file`).
   - validates structure (required `Student ID` column)
   - duplicates **within the file** (`DUPLICATE_IN_FILE`)
   - unregistered students → `INVALID` (students are **never** created here)
   - eligibility (`INELIGIBLE`), existing active allocations (`DUPLICATE_EXISTING`)
   - engine plan: `ALLOCATED` / `NO_BED_AVAILABLE` with reason + priority score
   - stores the batch (`allocation_batches`, status `PREVIEW`); **no writes**
     to `allocations` or `beds`
3. `POST /allocations/import/confirm { batchId }` — commits each allocation in
   its own transaction with bed row locking and full revalidation. Batch
   becomes `CONFIRMED`.
4. `GET /allocations/batches/:batchId/report/xlsx|csv` — downloadable result.

## 6. Tests

Backend (`dorm-management-api`):

- `test/allocation-engine.unit.spec.ts` — 13 deterministic engine tests
- `test/auto-allocation.e2e-spec.ts` — 12 import/preview/confirm/concurrency tests
- `test/allocation-lifecycle.e2e-spec.ts` — 10 manual/transfer/cancel/approval/RBAC/audit tests

Flutter (`dorm_mobile_app`):

- `test/allocation_controller_test.dart` — 7 controller tests with a fake Dio adapter

Commands:

```bash
cd dorm-management-api
DATABASE_URL="postgresql://postgres:postgres@127.0.0.1:5432/dorm_db" npm run build
DATABASE_URL="postgresql://postgres:postgres@127.0.0.1:5432/dorm_db" npx vitest run test/allocation-engine.unit.spec.ts
DATABASE_URL="postgresql://postgres:postgres@127.0.0.1:5432/dorm_db" npx vitest run --config ./vitest.config.e2e.ts test/allocation-lifecycle.e2e-spec.ts
DATABASE_URL="postgresql://postgres:postgres@127.0.0.1:5432/dorm_db" npx vitest run --config ./vitest.config.e2e.ts test/auto-allocation.e2e-spec.ts

cd dorm_mobile_app
flutter analyze
flutter test
```

## 7. Applying the migration

```bash
psql "$DATABASE_URL" -f dorm-management-api/migrations/007_allocation_system.sql
```
