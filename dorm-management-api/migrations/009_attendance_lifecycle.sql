-- 009: Complete Attendance Session Lifecycle
-- Extends the existing attendance_sessions / attendance_records tables with
-- scheduling, opening, closing, reopening, per-building scope, session
-- officers, policy resolution and audit trail. Reuses existing tables.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. attendance_sessions: full lifecycle + scheduling fields
-- ---------------------------------------------------------------------------
ALTER TABLE attendance_sessions
  ADD COLUMN IF NOT EXISTS title VARCHAR(160),
  ADD COLUMN IF NOT EXISTS attendance_type VARCHAR(40) NOT NULL DEFAULT 'NIGHT',
  ADD COLUMN IF NOT EXISTS building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS start_time TIME,
  ADD COLUMN IF NOT EXISTS scheduled_close_time TIME,
  ADD COLUMN IF NOT EXISTS attendance_date DATE NOT NULL DEFAULT CURRENT_DATE,
  ADD COLUMN IF NOT EXISTS expected_students INT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS instructions TEXT,
  ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'SCHEDULED',
  ADD COLUMN IF NOT EXISTS opened_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS opened_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS closed_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS closed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS reopened_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS reopened_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS reopen_reason TEXT,
  ADD COLUMN IF NOT EXISTS reopen_count INT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS close_summary JSONB,
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS cancelled_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS cancel_reason TEXT;

-- normalize any pre-existing statuses to the lifecycle vocabulary
UPDATE attendance_sessions SET status = 'OPEN' WHERE status IN ('OPENED','ACTIVE','IN_PROGRESS');
UPDATE attendance_sessions SET status = 'CLOSED' WHERE status IN ('COMPLETED','CLOSED_FINAL');
UPDATE attendance_sessions SET status = 'SCHEDULED' WHERE status IS NULL OR status = '';

CREATE INDEX IF NOT EXISTS idx_att_sessions_status ON attendance_sessions(status);
CREATE INDEX IF NOT EXISTS idx_att_sessions_building ON attendance_sessions(building_id);
CREATE INDEX IF NOT EXISTS idx_att_sessions_date ON attendance_sessions(attendance_date);
CREATE INDEX IF NOT EXISTS idx_att_sessions_type ON attendance_sessions(attendance_type);

-- A building can only have one OPEN session at a time per attendance type.
CREATE UNIQUE INDEX IF NOT EXISTS ux_att_sessions_open_building
  ON attendance_sessions(building_id, attendance_type)
  WHERE status = 'OPEN';

-- ---------------------------------------------------------------------------
-- 2. attendance_records: verification, verifier, status vocabulary
-- ---------------------------------------------------------------------------
ALTER TABLE attendance_records
  ADD COLUMN IF NOT EXISTS verified BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Normalize legacy status vocabulary (ON_LEAVE -> EXCUSED) to the required set.
UPDATE attendance_records SET status = 'EXCUSED' WHERE status = 'ON_LEAVE';
UPDATE attendance_records SET status = 'PRESENT'
  WHERE status NOT IN ('PRESENT','ABSENT','LATE','EXCUSED');

-- Duplicate attendance records for the same student + session are prevented
-- by the existing UNIQUE (session_id, student_id) constraint (migration 002).
CREATE INDEX IF NOT EXISTS idx_att_records_session ON attendance_records(session_id);
CREATE INDEX IF NOT EXISTS idx_att_records_student ON attendance_records(student_id);
CREATE INDEX IF NOT EXISTS idx_att_records_status ON attendance_records(status);

-- ---------------------------------------------------------------------------
-- 3. Session officers: assigned attendance officers (users) per session
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS attendance_session_officers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id UUID NOT NULL REFERENCES attendance_sessions(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (session_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_att_officers_session ON attendance_session_officers(session_id);
CREATE INDEX IF NOT EXISTS idx_att_officers_user ON attendance_session_officers(user_id);

-- ---------------------------------------------------------------------------
-- 4. Attendance audit trail (immutable lifecycle events)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS attendance_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id UUID NOT NULL REFERENCES attendance_sessions(id) ON DELETE CASCADE,
  action VARCHAR(40) NOT NULL,
  actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
  actor_role VARCHAR(40),
  details JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_att_audit_session ON attendance_audit_log(session_id);
CREATE INDEX IF NOT EXISTS idx_att_audit_created ON attendance_audit_log(created_at);

-- ---------------------------------------------------------------------------
-- 5. Back-fill building_id from the linked building (if any) and seed a
--    readable attendance type for old rows.
-- ---------------------------------------------------------------------------
UPDATE attendance_sessions SET attendance_type = 'NIGHT'
  WHERE attendance_type IS NULL OR attendance_type = '';
UPDATE attendance_sessions
  SET title = COALESCE(title, 'Night Attendance Check')
  WHERE title IS NULL;

COMMIT;