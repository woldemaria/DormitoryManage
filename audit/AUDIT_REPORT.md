# Dormitory Management System - Audit Report

## Backend
- NestJS, TypeScript, compiles successfully (npm run build).
- Prisma replaced by raw SQL migrations (001, 002). PostgreSQL schema present with 20 tables.
- Modules: auth, users, students, departments, dormitory, allocations, attendance, leaves, maintenance, complaints, clearance, reports, settings, notifications, announcements, audit.
- Auth smoke e2e: 2/3 passed (root GET / failure is test-only, not API).
- No root "/" route; Swagger at /api/docs.

## Frontend
- Flutter analyze: 10 issues, all info/warnings (no errors).
- Modules: auth, dashboard, students, users, buildings, rooms, allocations, attendance, leaves, departments, reports, settings, announcements, complaints, maintenance, clearance, audit.
- HTTP client: Dio; endpoints defined in lib/config/api_endpoints.dart.

## DB
- Foreign keys present; allocations has no unique constraint on active bed (risk of double allocation). Recommended unique partial index on allocations(bed_id) WHERE status='ACTIVE'.

## Integration
- Frontend endpoints need verification against backend routes; run manually per module.

## Next steps
- Add partial unique index on allocations.
- Verify each module's API integration end-to-end.
- Run flutter tests and backend tests per phase.
