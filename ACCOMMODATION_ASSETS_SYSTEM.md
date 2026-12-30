# Building, Floor, Room, Bed, Furniture & Maintenance Management

Woldia University Dormitory Management System — accommodation estate,
furniture/equipment inventory, maintenance workflow, and occupancy reporting.

---

## 1. Existing modules reused

| Area        | Existing implementation                                                | What was missing                                                                                            |
| ----------- | ---------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Buildings   | `dormitory/buildings` create/list, `building` columns name/code/gender | campus, type, floor count, description, image, status, update/delete, details, occupancy, supervisor, stats |
| Floors      | `dormitory/floors` create                                              | list, update, delete, name/status, occupancy                                                                |
| Rooms       | `dormitory/rooms` create/list, capacity/beds                           | full CRUD, filters, status computation, bed generation, details, allocated students                         |
| Beds        | `dormitory/beds` create, status patch                                  | full CRUD, bed type, maintenance, release, details, allocation history, deletion guards                     |
| Furniture   | _(none)_                                                               | complete inventory module (assets, categories, history, move, condition, exports)                           |
| Maintenance | `maintenance` create/list/status/assign/complete                       | expanded workflow (statuses, technician, costs, repair, photos, close, building/room/bed/asset targets)     |
| Allocation  | `allocations/*` (earlier work)                                         | integration: excludes maintenance beds, updates bed status, respects gender/capacity                        |
| RBAC        | JWT + `RolesGuard` + supervisor/proctor building assignments           | applied consistently across all new endpoints                                                               |

Existing tables **reused**: `buildings`, `floors`, `rooms`, `beds`, `students`,
`allocations`, `users`, `roles`, `supervisor_building_assignments`,
`proctor_building_assignments`, `maintenance_requests`, `audit_logs`.
**New tables:** `asset_categories`, `furniture_assets`, `asset_history`.

## 2. Database (migration `008_accommodation_assets.sql`)

- **buildings** — `campus`, `building_type`, `number_of_floors`, `description`,
  `image_url`, `status`, `created_at`, `updated_at`.
- **floors** — `name`, `status`, `updated_at`.
- **rooms** — `name`, `description`, `image_url`, `status`, `created_at`, `updated_at`.
- **beds** — `bed_type`, `maintenance_status`, `maintenance_notes`, `updated_at`.
- **asset_categories** — `code`, `name`, `description` (seeded BEDROOM_FURNITURE,
  ELECTRICAL_EQUIPMENT, OTHER_FACILITIES).
- **furniture_assets** — asset code/name, category FK, type, building/floor/room
  FKs, quantity, condition, purchase date/price, supplier, warranty, description,
  image, status, created/updated by.
- **asset_history** — immutable trail: action (REGISTERED, MOVED,
  CONDITION_UPDATE, MAINTENANCE_REQUESTED, MAINTENANCE_COMPLETED), from/to
  location, previous/new condition, notes, performed_by.
- **maintenance_requests** — `building_id`, `floor_id`, `bed_id`, `asset_id`,
  `title`, `technician_name`, `estimated_cost`, `actual_cost`,
  `repair_description`, `maintenance_date`, `before_image_url`,
  `after_image_url`, `rejection_reason`, `updated_at`.
- **view** `v_building_occupancy` — per-building occupancy helper.

Critical invariants enforced by the existing partial unique indexes (migration 003) plus transaction locks:

- one ACTIVE allocation per student (`ux_allocations_active_student`)
- one ACTIVE allocation per bed (`ux_allocations_active_bed`)
- occupied/reserved/maintenance beds cannot be allocated; status only becomes
  OCCUPIED/RESERVED through the allocation service
- room occupancy cannot exceed capacity (checked against beds + active allocations)

## 3. REST API (Swagger at `/api/docs`)

All routes are under `@Controller('accommodations')` (plus `@Controller('maintenance')`)
and are JWT + role guarded.

### Buildings

| Method | Path                                                                                         | Roles                                |
| ------ | -------------------------------------------------------------------------------------------- | ------------------------------------ |
| POST   | `/accommodations/buildings`                                                                  | ADMIN, DIRECTOR                      |
| GET    | `/accommodations/buildings` (search, status, campus, gender, page, limit, sortBy, sortOrder) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| GET    | `/accommodations/buildings/stats`                                                            | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| GET    | `/accommodations/buildings/:id` (details + floors + rooms)                                   | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| PATCH  | `/accommodations/buildings/:id`                                                              | ADMIN, DIRECTOR                      |
| PUT    | `/accommodations/buildings/:id/supervisor`                                                   | ADMIN, DIRECTOR                      |
| DELETE | `/accommodations/buildings/:id` (dependency-checked; archives if history exists)             | ADMIN, DIRECTOR                      |
| GET    | `/accommodations/buildings/:id/structure` (floor → room → bed tree)                          | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| GET    | `/accommodations/campus-overview` (Campus → Building)                                        | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |

### Floors

| Method | Path                                                    | Roles                                |
| ------ | ------------------------------------------------------- | ------------------------------------ |
| GET    | `/accommodations/floors?buildingId=`                    | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| POST   | `/accommodations/floors`                                | ADMIN, DIRECTOR, SUPERVISOR          |
| PATCH  | `/accommodations/floors/:id`                            | ADMIN, DIRECTOR, SUPERVISOR          |
| DELETE | `/accommodations/floors/:id` (blocked when rooms exist) | ADMIN, DIRECTOR                      |

### Rooms

| Method | Path                                                                                                                | Roles                                |
| ------ | ------------------------------------------------------------------------------------------------------------------- | ------------------------------------ |
| GET    | `/accommodations/rooms` (search, buildingId, floorId, status, roomType, gender, min/maxCapacity, page, limit, sort) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| POST   | `/accommodations/rooms`                                                                                             | ADMIN, DIRECTOR, SUPERVISOR          |
| GET    | `/accommodations/rooms/:id` (details + beds + allocated students)                                                   | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| PATCH  | `/accommodations/rooms/:id`                                                                                         | ADMIN, DIRECTOR, SUPERVISOR          |
| DELETE | `/accommodations/rooms/:id` (blocked when beds/active allocations exist)                                            | ADMIN, DIRECTOR                      |
| POST   | `/accommodations/rooms/:id/generate-beds`                                                                           | ADMIN, DIRECTOR, SUPERVISOR          |

Computed room status: `AVAILABLE`, `PARTIALLY_OCCUPIED`, `FULL`, `RESERVED`,
`MAINTENANCE`, `INACTIVE`, plus stored operational status (`ACTIVE`).

### Beds

| Method | Path                                                                                               | Roles                                |
| ------ | -------------------------------------------------------------------------------------------------- | ------------------------------------ |
| GET    | `/accommodations/beds` (buildingId, floorId, roomId, status, bedType, search, page, limit)         | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| POST   | `/accommodations/beds`                                                                             | ADMIN, DIRECTOR, SUPERVISOR          |
| GET    | `/accommodations/beds/:id` (details + current occupant + allocation history + maintenance history) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| PATCH  | `/accommodations/beds/:id`                                                                         | ADMIN, DIRECTOR, SUPERVISOR          |
| DELETE | `/accommodations/beds/:id` (archives if history exists)                                            | ADMIN, DIRECTOR                      |
| POST   | `/accommodations/beds/:id/release` (cancels active allocation, frees bed)                          | ADMIN, DIRECTOR, SUPERVISOR          |

Bed statuses: `AVAILABLE`, `OCCUPIED`, `RESERVED`, `MAINTENANCE`, `INACTIVE`.
Illegal manual transitions return 409 (e.g. OCCUPIED without allocation,
MAINTENANCE while occupied, AVAILABLE while an active allocation exists).

### Furniture & equipment

| Method | Path                                                                                                                      | Roles                                |
| ------ | ------------------------------------------------------------------------------------------------------------------------- | ------------------------------------ |
| GET    | `/accommodations/asset-categories`                                                                                        | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| POST   | `/accommodations/asset-categories`                                                                                        | ADMIN, DIRECTOR                      |
| GET    | `/accommodations/assets` (search, category, condition, status, buildingId, floorId, roomId, assetType, page, limit, sort) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| GET    | `/accommodations/assets/stats`                                                                                            | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| POST   | `/accommodations/assets`                                                                                                  | ADMIN, DIRECTOR, SUPERVISOR          |
| GET    | `/accommodations/assets/:id` (asset + history + maintenance)                                                              | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| PATCH  | `/accommodations/assets/:id`                                                                                              | ADMIN, DIRECTOR, SUPERVISOR          |
| DELETE | `/accommodations/assets/:id` (blocked when open maintenance)                                                              | ADMIN, DIRECTOR, SUPERVISOR          |
| POST   | `/accommodations/assets/:id/move`                                                                                         | ADMIN, DIRECTOR, SUPERVISOR          |
| POST   | `/accommodations/assets/:id/condition`                                                                                    | ADMIN, DIRECTOR, SUPERVISOR          |
| GET    | `/accommodations/assets/report/xlsx\|csv\|pdf`                                                                            | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |

Conditions: `NEW`, `GOOD`, `FAIR`, `DAMAGED`, `UNDER_MAINTENANCE`, `UNUSABLE`.
Statuses: `ACTIVE`, `IN_STORAGE`, `RETIRED`, `DISPOSED`.

### Maintenance

| Method | Path                                                                                          | Roles                                               |
| ------ | --------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| POST   | `/maintenance` (building/floor/room/bed/asset target)                                         | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR, STUDENT       |
| GET    | `/maintenance` (status, priority, category, buildingId, roomId, assetId, search, page, limit) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR, STUDENT (own) |
| GET    | `/maintenance/stats`                                                                          | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                |
| GET    | `/maintenance/:id`                                                                            | ADMIN .. STUDENT (own)                              |
| PATCH  | `/maintenance/:id` (status, technician, costs, dates, photos, repair)                         | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                |
| POST   | `/maintenance/:id/assign`                                                                     | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                |
| POST   | `/maintenance/:id/close`                                                                      | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR                |
| PATCH  | `/maintenance/:id/status`, `/:id/complete`, `/:id/assign-legacy`                              | legacy aliases                                      |

Statuses: `REPORTED`, `PENDING`, `ASSIGNED`, `IN_PROGRESS`, `COMPLETED`,
`REJECTED`. Completing a request restores the affected asset condition
(`UNDER_MAINTENANCE → GOOD`) and frees a `MAINTENANCE` bed. Reporting a bed
flags it `MAINTENANCE`; reporting an asset sets `UNDER_MAINTENANCE`.

### Occupancy reports

| Method | Path                                                             | Roles                                |
| ------ | ---------------------------------------------------------------- | ------------------------------------ |
| GET    | `/accommodations/occupancy-report` (summary + buildings + rooms) | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |
| GET    | `/accommodations/occupancy-report/xlsx\|csv`                     | ADMIN, DIRECTOR, SUPERVISOR, PROCTOR |

## 4. Flutter implementation (`lib/modules/accommodations`)

- `controllers/accommodations_controller.dart` — full API controller + models
  (building, floor, room, bed, asset, maintenance, occupancy summary).
- `widgets/accommodation_widgets.dart` — shared cards, chips, progress bars,
  bed visual, dropdown, empty/error states.
- `views/` — 12 screens:
  `building_dashboard_view`, `building_list_view`, `building_details_view`,
  `floor_management_view`, `room_list_view`, `room_details_view`,
  `bed_details_view`, `bed_management_view`, `furniture_inventory_view`,
  `asset_details_view`, `maintenance_management_view`,
  `occupancy_report_view`.

`main.dart` registers `AccommodationsController` on the shared `ApiClient`
and routes the `buildings`, `rooms`, and `maintenance` modules to the new
dashboard / management screens. Legacy `BuildingsController`, `RoomsController`
and `MaintenanceController` remain for compatibility.

## 5. Tests

Backend (`dorm-management-api`):

- `test/accommodations.e2e-spec.ts` — 17 tests (buildings CRUD/delete
  dependencies/supervisor/stats/structure, floors, rooms, bed generation,
  bed status rules, release, assets CRUD/move/condition/stats/CSV/XLSX/PDF,
  maintenance workflow incl. bed + asset restoration, occupancy report, RBAC)
- `test/helpers/seed-fixtures.ts` — restores seeded accommodation fixtures so
  suites that truncate do not break the allocation suites.

Flutter:

- `test/accommodations_controller_test.dart` — 9 tests (buildings, rooms,
  assets, moves/condition, maintenance, occupancy, bed generation, release
  conflicts).

Commands:

```bash
cd dorm-management-api
npm run build
DATABASE_URL="$DATABASE_URL" npx vitest run test/allocation-engine.unit.spec.ts
DATABASE_URL="$DATABASE_URL" npx vitest run --config ./vitest.config.e2e.ts test/accommodations.e2e-spec.ts
DATABASE_URL="$DATABASE_URL" npx vitest run --config ./vitest.config.e2e.ts   # runs sequentially

cd ../dorm_mobile_app
flutter analyze
flutter test
```

## 6. Applying the migration

```bash
psql "$DATABASE_URL" -f dorm-management-api/migrations/008_accommodation_assets.sql
```
