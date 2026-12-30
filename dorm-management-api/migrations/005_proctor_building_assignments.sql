CREATE TABLE IF NOT EXISTS proctor_building_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  proctor_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  building_id UUID NOT NULL REFERENCES buildings(id) ON DELETE CASCADE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (proctor_id, building_id)
);

CREATE INDEX IF NOT EXISTS idx_pba_proctor
  ON proctor_building_assignments(proctor_id);

CREATE INDEX IF NOT EXISTS idx_pba_building
  ON proctor_building_assignments(building_id);

CREATE INDEX IF NOT EXISTS idx_pba_active
  ON proctor_building_assignments(is_active);
