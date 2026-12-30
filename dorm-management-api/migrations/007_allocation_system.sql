-- 007: Intelligent student dormitory allocation (single consolidated migration)
-- Policy/rule storage, approval columns, transfer requests, preview batches,
-- immutable audit logs and allocation statistics.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Allocation approval workflow / history columns
-- ---------------------------------------------------------------------------
ALTER TABLE allocations
  ADD COLUMN IF NOT EXISTS source VARCHAR(40) NOT NULL DEFAULT 'MANUAL',
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejected_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
  ADD COLUMN IF NOT EXISTS cancelled_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cancel_reason TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_allocations_student ON allocations(student_id);
CREATE INDEX IF NOT EXISTS idx_allocations_bed ON allocations(bed_id);
CREATE INDEX IF NOT EXISTS idx_allocations_academic_year ON allocations(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_allocations_status ON allocations(status);
CREATE INDEX IF NOT EXISTS idx_allocations_source ON allocations(source);

-- ---------------------------------------------------------------------------
-- 2. Student allocation eligibility fields
-- ---------------------------------------------------------------------------
ALTER TABLE students
  ADD COLUMN IF NOT EXISTS eligible_for_allocation BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS eligible_for_allocation_reason TEXT,
  ADD COLUMN IF NOT EXISTS accessibility_required BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS has_disability BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS special_accommodation TEXT,
  ADD COLUMN IF NOT EXISTS is_returning_student BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS preferences JSONB NOT NULL DEFAULT '{}'::jsonb;
CREATE INDEX IF NOT EXISTS idx_students_eligible_alloc ON students(eligible_for_allocation);

-- ---------------------------------------------------------------------------
-- 3. Building / room / bed allocation properties
-- ---------------------------------------------------------------------------
ALTER TABLE buildings
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS is_accessible BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS min_year_of_study INT,
  ADD COLUMN IF NOT EXISTS max_year_of_study INT,
  ADD COLUMN IF NOT EXISTS department_restriction JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS academic_year_restriction JSONB NOT NULL DEFAULT '[]'::jsonb;
CREATE INDEX IF NOT EXISTS idx_buildings_active ON buildings(is_active);

ALTER TABLE rooms
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS is_accessible BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS gender_restriction VARCHAR(16),
  ADD COLUMN IF NOT EXISTS min_year_of_study INT,
  ADD COLUMN IF NOT EXISTS max_year_of_study INT,
  ADD COLUMN IF NOT EXISTS department_restriction JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS special_needs TEXT,
  ADD COLUMN IF NOT EXISTS priority INT NOT NULL DEFAULT 0;
CREATE INDEX IF NOT EXISTS idx_rooms_active ON rooms(is_active);

ALTER TABLE beds
  ADD COLUMN IF NOT EXISTS is_accessible BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS notes TEXT;
CREATE INDEX IF NOT EXISTS idx_beds_accessible ON beds(is_accessible);
CREATE INDEX IF NOT EXISTS idx_beds_status ON beds(status);
CREATE INDEX IF NOT EXISTS idx_floors_building ON floors(building_id);
CREATE INDEX IF NOT EXISTS idx_rooms_floor ON rooms(floor_id);
CREATE INDEX IF NOT EXISTS idx_beds_room ON beds(room_id);

-- ---------------------------------------------------------------------------
-- 4. Server-side bulk preview / confirm batches
--    Keeps compatibility with the parallel "allocation intelligence" shape
--    (id + batch_id) while expose-ability of the required joinable key.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS allocation_batches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id VARCHAR(80) UNIQUE NOT NULL,
  kind VARCHAR(40) NOT NULL DEFAULT 'AUTO_ALLOCATE',
  format VARCHAR(10),
  source_file_name VARCHAR(255),
  uploaded_by UUID REFERENCES users(id) ON DELETE SET NULL,
  academic_year_id UUID REFERENCES academic_years(id) ON DELETE SET NULL,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  summary JSONB NOT NULL DEFAULT '{}'::jsonb,
  status VARCHAR(20) NOT NULL DEFAULT 'PREVIEW',
  confirmed_by UUID REFERENCES users(id) ON DELETE SET NULL,
  confirmed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_allocation_batches_batch_id ON allocation_batches(batch_id);
CREATE INDEX IF NOT EXISTS idx_allocation_batches_status ON allocation_batches(status);
CREATE INDEX IF NOT EXISTS idx_allocation_batches_uploaded_by ON allocation_batches(uploaded_by);

-- ---------------------------------------------------------------------------
-- 5. Transfer requests
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS transfer_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  from_allocation_id UUID REFERENCES allocations(id) ON DELETE SET NULL,
  requested_bed_id UUID REFERENCES beds(id) ON DELETE SET NULL,
  requested_building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
  requested_room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
  reason TEXT,
  status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
  reviewed_by UUID REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at TIMESTAMPTZ,
  review_notes TEXT,
  new_allocation_id UUID REFERENCES allocations(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_transfer_requests_student ON transfer_requests(student_id);
CREATE INDEX IF NOT EXISTS idx_transfer_requests_status ON transfer_requests(status);

-- ---------------------------------------------------------------------------
-- 6. Immutable audit log enforcement
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION audit_logs_are_immutable() RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION 'audit_logs rows are immutable (attempted % on %)', TG_OP, OLD.id;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_audit_logs_immutable ON audit_logs;
CREATE TRIGGER trg_audit_logs_immutable
  BEFORE UPDATE OR DELETE ON audit_logs
  FOR EACH ROW EXECUTE FUNCTION audit_logs_are_immutable();

-- ---------------------------------------------------------------------------
-- 7. Allocation statistics helper view
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_allocation_statistics AS
SELECT
  (SELECT COUNT(*)::int FROM students) AS total_students,
  (SELECT COUNT(*)::int FROM students WHERE eligible_for_allocation = TRUE) AS eligible_students,
  (SELECT COUNT(DISTINCT a.student_id)::int FROM allocations a WHERE a.status = 'ACTIVE') AS allocated_students,
  (SELECT COUNT(*)::int FROM beds) AS total_beds,
  (SELECT COUNT(*)::int FROM beds WHERE status = 'AVAILABLE') AS available_beds,
  (SELECT COUNT(*)::int FROM beds WHERE status = 'OCCUPIED') AS occupied_beds,
  (SELECT COUNT(*)::int FROM beds WHERE status = 'RESERVED') AS reserved_beds,
  (SELECT COUNT(*)::int FROM beds WHERE status = 'MAINTENANCE') AS maintenance_beds;

-- ---------------------------------------------------------------------------
-- 8. Default allocation policy setting
-- ---------------------------------------------------------------------------
INSERT INTO system_settings (key, value, updated_at)
VALUES ('allocation_policy', '{}'::jsonb, NOW())
ON CONFLICT (key) DO NOTHING;

COMMIT;