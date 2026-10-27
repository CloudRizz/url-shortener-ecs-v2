-- Initial PostgreSQL schema for URL Shortener ECS v2.
-- Run using a dedicated database migration account.

-- URL mappings used by the Python API.
CREATE TABLE IF NOT EXISTS urls (
    id TEXT PRIMARY KEY,
    url TEXT NOT NULL,
    clicks INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Individual click events processed by the Go worker.
CREATE TABLE IF NOT EXISTS click_events (
    id SERIAL PRIMARY KEY,
    short_code VARCHAR(16) NOT NULL,
    ip_address VARCHAR(45),
    user_agent TEXT,
    referer TEXT,
    clicked_at TIMESTAMP NOT NULL,
    processed_at TIMESTAMP DEFAULT NOW()
);

-- Add the SQS message ID for idempotent processing.
ALTER TABLE click_events
    ADD COLUMN IF NOT EXISTS message_id TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS idx_click_events_message_id
    ON click_events(message_id);

CREATE INDEX IF NOT EXISTS idx_click_events_short_code
    ON click_events(short_code);

CREATE INDEX IF NOT EXISTS idx_click_events_clicked_at
    ON click_events(clicked_at);

-- Aggregated hourly analytics.
CREATE TABLE IF NOT EXISTS click_stats_hourly (
    short_code VARCHAR(16) NOT NULL,
    hour TIMESTAMP NOT NULL,
    clicks INTEGER DEFAULT 0,
    unique_ips INTEGER DEFAULT 0,
    PRIMARY KEY (short_code, hour)
);
