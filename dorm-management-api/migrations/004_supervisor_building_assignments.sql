CREATE TABLE IF NOT EXISTS supervisor_building_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  supervisor_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  building_id UUID NOT NULL REFERENCES buildings(id) ON DELETE CASCADE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (supervisor_id, building_id)
);

CREATE INDEX IF NOT EXISTS idx_sba_supervisor ON supervisor_building_assignments(supervisor_id);
CREATE INDEX IF NOT EXISTS idx_sba_building ON supervisor_building_assignments(building_id);
CREATE INDEX IF NOT EXISTS idx_sba_active ON supervisor_building_assignments(is_active);
