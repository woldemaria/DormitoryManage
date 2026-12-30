BEGIN;

ALTER TABLE students
ADD COLUMN IF NOT EXISTS status VARCHAR(20)
NOT NULL DEFAULT 'ACTIVE';

CREATE TABLE IF NOT EXISTS student_building_eligibilities (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    student_id UUID NOT NULL
        REFERENCES students(id) ON DELETE CASCADE,

    building_id UUID NOT NULL
        REFERENCES buildings(id) ON DELETE CASCADE,

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    assigned_by UUID
        REFERENCES users(id) ON DELETE SET NULL,

    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    revoked_at TIMESTAMPTZ,

    CONSTRAINT uq_student_building_eligibility
        UNIQUE (student_id, building_id)
);

CREATE INDEX IF NOT EXISTS idx_sbe_student_active
ON student_building_eligibilities(student_id, is_active);

CREATE INDEX IF NOT EXISTS idx_sbe_building_active
ON student_building_eligibilities(building_id, is_active);

CREATE INDEX IF NOT EXISTS idx_students_status
ON students(status);

COMMIT;
