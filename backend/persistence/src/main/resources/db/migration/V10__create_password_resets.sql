CREATE TABLE patient_password_resets (
    patient_id BIGINT PRIMARY KEY REFERENCES patient_accounts(patient_id) ON DELETE CASCADE,
    token_hash CHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    consumed_at TIMESTAMPTZ,
    CONSTRAINT password_reset_expiry_valid CHECK (expires_at > created_at)
);
