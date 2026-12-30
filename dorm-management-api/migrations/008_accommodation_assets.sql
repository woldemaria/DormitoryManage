-- 008: Complete Building, Floor, Room, Bed, Furniture & Maintenance Management
-- Extends the existing accommodation tables with the full management fields
-- and adds the furniture/equipment inventory and richer maintenance workflow.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Buildings: campus, type, floors count, description, image, status
-- ---------------------------------------------------------------------------
ALTER TABLE buildings
  ADD COLUMN IF NOT EXISTS campus VARCHAR(120),
  ADD COLUMN IF NOT EXISTS building_type VARCHAR(40) NOT NULL DEFAULT 'DORMITORY',
  ADD COLUMN IF NOT EXISTS number_of_floors INT,
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS image_url TEXT,
  ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_buildings_status ON buildings(status);
CREATE INDEX IF NOT EXISTS idx_buildings_campus ON buildings(campus);

-- ---------------------------------------------------------------------------
-- 2. Floors: name, status
-- ---------------------------------------------------------------------------
ALTER TABLE floors
  ADD COLUMN IF NOT EXISTS name VARCHAR(80),
  ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_floors_status ON floors(status);

-- ---------------------------------------------------------------------------
-- 3. Rooms: name, description, image, status
-- ---------------------------------------------------------------------------
ALTER TABLE rooms
  ADD COLUMN IF NOT EXISTS name VARCHAR(80),
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS image_url TEXT,
  ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_rooms_status ON rooms(status);

-- ---------------------------------------------------------------------------
-- 4. Beds: bed type, maintenance status/notes
-- ---------------------------------------------------------------------------
ALTER TABLE beds
  ADD COLUMN IF NOT EXISTS bed_type VARCHAR(40) NOT NULL DEFAULT 'STANDARD',
  ADD COLUMN IF NOT EXISTS maintenance_status VARCHAR(30) NOT NULL DEFAULT 'NONE',
  ADD COLUMN IF NOT EXISTS maintenance_notes TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_beds_type ON beds(bed_type);

-- ---------------------------------------------------------------------------
-- 5. Furniture & equipment inventory (separate from bed occupancy)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS asset_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code VARCHAR(40) UNIQUE NOT NULL,
  name VARCHAR(80) NOT NULL,
  description TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO asset_categories (code, name, description) VALUES
  ('BEDROOM_FURNITURE', 'Bedroom Furniture', 'Beds, mattresses, chairs, tables, desks, wardrobes, lockers, shelves, bedside tables'),
  ('ELECTRICAL_EQUIPMENT', 'Electrical Equipment', 'Lights, fans, power outlets and electrical equipment'),
  ('OTHER_FACILITIES', 'Other Facilities', 'Curtains, windows, doors, waste bins and cleaning equipment')
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS furniture_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  asset_name VARCHAR(120) NOT NULL,
  asset_code VARCHAR(60) UNIQUE NOT NULL,
  category VARCHAR(40) NOT NULL REFERENCES asset_categories(code) ON UPDATE CASCADE,
  asset_type VARCHAR(80),
  building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
  floor_id UUID REFERENCES floors(id) ON DELETE SET NULL,
  room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
  quantity INT NOT NULL DEFAULT 1,
  condition VARCHAR(30) NOT NULL DEFAULT 'GOOD',
  purchase_date DATE,
  purchase_price NUMERIC(12,2),
  supplier VARCHAR(160),
  warranty_information TEXT,
  description TEXT,
  image_url TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_furniture_category ON furniture_assets(category);
CREATE INDEX IF NOT EXISTS idx_furniture_room ON furniture_assets(room_id);
CREATE INDEX IF NOT EXISTS idx_furniture_building ON furniture_assets(building_id);
CREATE INDEX IF NOT EXISTS idx_furniture_condition ON furniture_assets(condition);
CREATE INDEX IF NOT EXISTS idx_furniture_status ON furniture_assets(status);

-- Asset movement / change history (immutable audit trail for furniture)
CREATE TABLE IF NOT EXISTS asset_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  asset_id UUID NOT NULL REFERENCES furniture_assets(id) ON DELETE CASCADE,
  action VARCHAR(40) NOT NULL,
  from_building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
  from_floor_id UUID REFERENCES floors(id) ON DELETE SET NULL,
  from_room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
  to_building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
  to_floor_id UUID REFERENCES floors(id) ON DELETE SET NULL,
  to_room_id UUID REFERENCES rooms(id) ON DELETE SET NULL,
  previous_condition VARCHAR(30),
  new_condition VARCHAR(30),
  notes TEXT,
  performed_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_asset_history_asset ON asset_history(asset_id);

-- ---------------------------------------------------------------------------
-- 6. Maintenance workflow extensions
-- ---------------------------------------------------------------------------
ALTER TABLE maintenance_requests
  ADD COLUMN IF NOT EXISTS building_id UUID REFERENCES buildings(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS floor_id UUID REFERENCES floors(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS bed_id UUID REFERENCES beds(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS asset_id UUID REFERENCES furniture_assets(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS title VARCHAR(160),
  ADD COLUMN IF NOT EXISTS technician_name VARCHAR(120),
  ADD COLUMN IF NOT EXISTS estimated_cost NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS actual_cost NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS repair_description TEXT,
  ADD COLUMN IF NOT EXISTS maintenance_date DATE,
  ADD COLUMN IF NOT EXISTS before_image_url TEXT,
  ADD COLUMN IF NOT EXISTS after_image_url TEXT,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_maintenance_status ON maintenance_requests(status);
CREATE INDEX IF NOT EXISTS idx_maintenance_asset ON maintenance_requests(asset_id);
CREATE INDEX IF NOT EXISTS idx_maintenance_bed ON maintenance_requests(bed_id);

-- ---------------------------------------------------------------------------
-- 7. Building occupancy helper view
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_building_occupancy AS
SELECT
  b.id AS building_id,
  b.name,
  b.code,
  b.campus,
  b.status,
  b.gender,
  (SELECT COUNT(*)::int FROM floors f WHERE f.building_id = b.id) AS floor_count,
  (SELECT COUNT(*)::int FROM rooms r
     INNER JOIN floors f2 ON f2.id = r.floor_id
     WHERE f2.building_id = b.id) AS room_count,
  COALESCE(beds.total_beds, 0) AS total_beds,
  COALESCE(beds.occupied_beds, 0) AS occupied_beds,
  COALESCE(beds.reserved_beds, 0) AS reserved_beds,
  COALESCE(beds.available_beds, 0) AS available_beds,
  COALESCE(beds.maintenance_beds, 0) AS maintenance_beds
FROM buildings b
LEFT JOIN (
  SELECT f.building_id,
         COUNT(bd.id)::int AS total_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'OCCUPIED')::int AS occupied_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'RESERVED')::int AS reserved_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'AVAILABLE')::int AS available_beds,
         COUNT(bd.id) FILTER (WHERE bd.status = 'MAINTENANCE')::int AS maintenance_beds
  FROM beds bd
  INNER JOIN rooms r ON r.id = bd.room_id
  INNER JOIN floors f ON f.id = r.floor_id
  GROUP BY f.building_id
) beds ON beds.building_id = b.id;

COMMIT;