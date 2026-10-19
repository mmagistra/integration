CREATE TABLE IF NOT EXISTS spares_catalog (
    spare_code      VARCHAR(64) PRIMARY KEY,
    name            VARCHAR(255) NOT NULL,
    description     TEXT,
    part_type       VARCHAR(64),
    status          VARCHAR(64),
    price           NUMERIC(12, 2),
    quantity        INTEGER,
    cms_updated_at  VARCHAR(64),
    is_active       BOOLEAN DEFAULT TRUE,
    first_synced_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    last_updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    archived_at     TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_spares_catalog_active ON spares_catalog (is_active);

CREATE OR REPLACE VIEW v_active_spares_report AS
SELECT
    spare_code,
    name,
    COALESCE(description, '') AS description,
    COALESCE(part_type, '') AS part_type,
    COALESCE(status, '') AS status,
    trim_scale(price)::TEXT AS price,
    quantity,
    COALESCE(cms_updated_at, '') AS cms_updated_at
FROM spares_catalog
WHERE is_active = TRUE
ORDER BY spare_code;
