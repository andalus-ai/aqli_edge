-- AQLI Edge orchestration schema v1 (SQLite).
-- Apply through a migration runner; timestamps are UTC epoch microseconds.
PRAGMA foreign_keys = ON;

CREATE TABLE schema_migrations (
  version INTEGER PRIMARY KEY CHECK (version > 0),
  name TEXT NOT NULL UNIQUE,
  checksum_sha256 TEXT NOT NULL CHECK (length(checksum_sha256) = 64),
  applied_at_us INTEGER NOT NULL CHECK (applied_at_us >= 0)
);
CREATE TABLE tasks (
  task_id TEXT PRIMARY KEY,
  status TEXT NOT NULL CHECK (status IN ('accepted','validated','planned','queued','running','compensating','compensated','completed','failed','cancelled','rejected')),
  version INTEGER NOT NULL CHECK (version >= 0),
  request_schema_version INTEGER NOT NULL CHECK (request_schema_version > 0),
  request_json TEXT NOT NULL,
  accepted_at_us INTEGER NOT NULL CHECK (accepted_at_us >= 0),
  updated_at_us INTEGER NOT NULL CHECK (updated_at_us >= accepted_at_us),
  cancellation_requested INTEGER NOT NULL DEFAULT 0 CHECK (cancellation_requested IN (0,1)),
  terminal_at_us INTEGER,
  output_ref TEXT,
  error_code TEXT,
  error_message TEXT
);
CREATE TABLE idempotency_records (
  scope TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  request_fingerprint_sha256 TEXT NOT NULL CHECK (length(request_fingerprint_sha256) = 64),
  task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE RESTRICT,
  created_at_us INTEGER NOT NULL CHECK (created_at_us >= 0),
  PRIMARY KEY (scope, idempotency_key)
);
CREATE TABLE execution_plans (
  task_id TEXT PRIMARY KEY REFERENCES tasks(task_id) ON DELETE RESTRICT,
  plan_schema_version INTEGER NOT NULL CHECK (plan_schema_version > 0),
  plan_json TEXT NOT NULL,
  capability_snapshot_id TEXT NOT NULL,
  created_at_us INTEGER NOT NULL CHECK (created_at_us >= 0)
);
CREATE TABLE capacity_snapshots (
  snapshot_id TEXT PRIMARY KEY,
  captured_at_us INTEGER NOT NULL CHECK (captured_at_us >= 0),
  expires_at_us INTEGER NOT NULL CHECK (expires_at_us > captured_at_us),
  memory_capacity_bytes INTEGER NOT NULL CHECK (memory_capacity_bytes >= 0),
  cpu_capacity_slots INTEGER NOT NULL CHECK (cpu_capacity_slots >= 0),
  accelerator_capacity INTEGER NOT NULL CHECK (accelerator_capacity >= 0)
);
CREATE TABLE capacity_backend_limits (
  snapshot_id TEXT NOT NULL REFERENCES capacity_snapshots(snapshot_id) ON DELETE RESTRICT,
  backend_id TEXT NOT NULL,
  session_capacity INTEGER NOT NULL CHECK (session_capacity >= 0),
  PRIMARY KEY (snapshot_id, backend_id)
);
CREATE TABLE capacity_accelerator_limits (
  snapshot_id TEXT NOT NULL REFERENCES capacity_snapshots(snapshot_id) ON DELETE RESTRICT,
  accelerator_id TEXT NOT NULL,
  slot_capacity INTEGER NOT NULL CHECK (slot_capacity >= 0),
  PRIMARY KEY (snapshot_id, accelerator_id)
);
CREATE TABLE resource_reservations (
  reservation_id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL UNIQUE REFERENCES tasks(task_id) ON DELETE RESTRICT,
  capacity_snapshot_id TEXT NOT NULL REFERENCES capacity_snapshots(snapshot_id) ON DELETE RESTRICT,
  memory_bytes INTEGER NOT NULL CHECK (memory_bytes >= 0),
  cpu_slots INTEGER NOT NULL CHECK (cpu_slots >= 0),
  accelerator_id TEXT,
  state TEXT NOT NULL CHECK (state IN ('held','released')),
  created_at_us INTEGER NOT NULL CHECK (created_at_us >= 0),
  released_at_us INTEGER
);
CREATE TABLE reservation_backend_claims (
  reservation_id TEXT NOT NULL REFERENCES resource_reservations(reservation_id) ON DELETE RESTRICT,
  backend_id TEXT NOT NULL,
  session_count INTEGER NOT NULL CHECK (session_count > 0),
  PRIMARY KEY (reservation_id, backend_id)
);
CREATE TABLE worker_leases (
  task_id TEXT PRIMARY KEY REFERENCES tasks(task_id) ON DELETE RESTRICT,
  lease_id TEXT NOT NULL UNIQUE,
  owner_id TEXT NOT NULL,
  fencing_token INTEGER NOT NULL CHECK (fencing_token > 0),
  expires_at_us INTEGER NOT NULL CHECK (expires_at_us >= 0),
  acquired_at_us INTEGER NOT NULL CHECK (acquired_at_us >= 0),
  CHECK (expires_at_us > acquired_at_us)
);
CREATE TABLE stage_checkpoints (
  task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE RESTRICT,
  stage_id TEXT NOT NULL,
  sequence INTEGER NOT NULL CHECK (sequence >= 0),
  progress REAL CHECK (progress IS NULL OR (progress >= 0 AND progress <= 1)),
  checkpoint_ref TEXT,
  recorded_at_us INTEGER NOT NULL CHECK (recorded_at_us >= 0),
  fencing_token INTEGER NOT NULL CHECK (fencing_token > 0),
  content_fingerprint_sha256 TEXT NOT NULL CHECK (length(content_fingerprint_sha256) = 64),
  PRIMARY KEY (task_id, stage_id, sequence)
);
CREATE TABLE task_events (
  event_id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE RESTRICT,
  event_type TEXT NOT NULL,
  task_version INTEGER NOT NULL CHECK (task_version >= 0),
  occurred_at_us INTEGER NOT NULL CHECK (occurred_at_us >= 0),
  event_json TEXT NOT NULL
);
CREATE TABLE outbox_events (
  event_id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE RESTRICT,
  event_type TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  created_at_us INTEGER NOT NULL CHECK (created_at_us >= 0),
  available_at_us INTEGER NOT NULL CHECK (available_at_us >= created_at_us),
  attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  delivered_at_us INTEGER,
  last_error_code TEXT
);
CREATE INDEX idx_tasks_queue ON tasks(status, updated_at_us, task_id);
CREATE INDEX idx_worker_leases_expiry ON worker_leases(expires_at_us);
CREATE INDEX idx_outbox_pending ON outbox_events(delivered_at_us, available_at_us, created_at_us);
CREATE INDEX idx_task_events_task_version ON task_events(task_id, task_version);
CREATE INDEX idx_checkpoints_task_stage ON stage_checkpoints(task_id, stage_id, sequence);
