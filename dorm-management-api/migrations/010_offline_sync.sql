-- 010: Offline-first synchronization support
-- Adds an idempotent client-operation ledger so mobile devices can safely
-- replay queued operations (attendance, leave requests, complaints) without
-- duplicate submissions, and tracks device metadata.

BEGIN;

CREATE TABLE IF NOT EXISTS sync_operations (
  operation_id UUID PRIMARY KEY,
  user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  device_id VARCHAR(120),
  operation_type VARCHAR(40) NOT NULL,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
  result JSONB,
  error_message TEXT,
  client_created_at TIMESTAMPTZ,
  received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_sync_ops_user ON sync_operations(user_id);
CREATE INDEX IF NOT EXISTS idx_sync_ops_type ON sync_operations(operation_type);
CREATE INDEX IF NOT EXISTS idx_sync_ops_status ON sync_operations(status);
CREATE INDEX IF NOT EXISTS idx_sync_ops_received ON sync_operations(received_at);

-- Track the originating device/offline flag on records created via sync.
ALTER TABLE attendance_records
  ADD COLUMN IF NOT EXISTS device_id VARCHAR(120),
  ADD COLUMN IF NOT EXISTS client_recorded_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS offline_created BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE leaves
  ADD COLUMN IF NOT EXISTS device_id VARCHAR(120),
  ADD COLUMN IF NOT EXISTS offline_created BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE complaints
  ADD COLUMN IF NOT EXISTS device_id VARCHAR(120),
  ADD COLUMN IF NOT EXISTS offline_created BOOLEAN NOT NULL DEFAULT FALSE;

-- Helpful updated_at markers for pull-based delta sync (create if absent).
ALTER TABLE students ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_students_updated ON students(updated_at);
CREATE INDEX IF NOT EXISTS idx_notifications_updated ON notifications(updated_at);

COMMIT;