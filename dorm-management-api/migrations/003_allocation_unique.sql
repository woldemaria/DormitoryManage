-- Prevent duplicate active allocations per bed and per student
CREATE UNIQUE INDEX IF NOT EXISTS ux_allocations_active_bed ON allocations(bed_id) WHERE status='ACTIVE';
CREATE UNIQUE INDEX IF NOT EXISTS ux_allocations_active_student ON allocations(student_id) WHERE status='ACTIVE';
