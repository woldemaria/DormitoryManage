---
description: A description of your rule
---

Your rule content
MPLEMENT FULLY AUTOMATIC STUDENT DORMITORY ALLOCATION FROM EXCEL.

I want a system where ADMIN uploads one Excel file containing student information, and the system automatically:

Reads all student records.

Validates student information.

Registers valid students in PostgreSQL.

Automatically finds available dormitory buildings.

Automatically selects eligible rooms.

Automatically assigns available beds.

Saves student-room-bed relationships.

Updates bed occupancy status.

Generates an Excel report showing each student's assigned building, room, and bed.

IMPORTANT: ADMIN must NOT manually select buildings, rooms, or beds for each student.

AUTOMATIC ALLOCATION RULES:

Use actual available buildings, rooms, and beds from PostgreSQL.

Respect student gender and dormitory eligibility restrictions.

Respect room capacity.

Never assign an occupied bed.

Never assign the same bed to two students.

Never create duplicate active allocations.

Preserve existing allocations.

Handle insufficient available beds without losing student records.

Use concurrency-safe database transactions.

EXCEL COLUMNS:

Use existing database schema and required fields. At minimum, support: Student ID, Full Name, Gender, Email, Phone, Department, Academic Year.

Do not require Building, Room, or Bed columns in the uploaded file. These must be generated automatically by the allocation engine.

WORKFLOW:

Upload Excel → Validate → Register Students → Automatically Allocate Beds → Save Results → Download Allocated Students Excel.

Show:

Total students.

Successfully registered students.

Successfully allocated students.

Students awaiting allocation.

Invalid rows.

Allocation failures and reasons.

BACKEND: Implement real NestJS APIs and Prisma database operations.

FLUTTER: Implement a professional Excel upload interface using existing GetX architecture.

SECURITY: ADMIN only. Preserve existing five-role RBAC. Do not trust Excel for allocation IDs. Do not use mock data.

TEST: Test actual database allocation, gender restrictions, occupied beds, insufficient beds, duplicate students, and concurrent imports.

Inspect existing implementation before changing files. Preserve working functionality. Run TypeScript compilation, backend tests, and flutter analyze.

Do not claim completion until actual Excel import and automatic allocation work end-to-end.
