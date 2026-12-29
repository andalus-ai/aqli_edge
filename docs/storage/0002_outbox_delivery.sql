-- AQLI Edge orchestration schema v2: fenced outbox delivery.
-- Forward-only: preserve 0001 checksum and add durable delivery ownership.
ALTER TABLE outbox_events ADD COLUMN delivery_lease_id TEXT;
ALTER TABLE outbox_events ADD COLUMN delivery_owner_id TEXT;
ALTER TABLE outbox_events ADD COLUMN delivery_fencing_token INTEGER NOT NULL DEFAULT 0 CHECK (delivery_fencing_token >= 0);
ALTER TABLE outbox_events ADD COLUMN delivery_expires_at_us INTEGER;
ALTER TABLE outbox_events ADD COLUMN dead_lettered_at_us INTEGER;
CREATE INDEX idx_outbox_claimable ON outbox_events(delivered_at_us, dead_lettered_at_us, available_at_us, delivery_expires_at_us, created_at_us);
