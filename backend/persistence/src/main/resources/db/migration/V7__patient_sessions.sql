CREATE TABLE patient_sessions (
    token_hash CHAR(64) PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patient_accounts(patient_id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    CHECK (expires_at > created_at)
);
CREATE INDEX patient_sessions_expiry_idx ON patient_sessions (expires_at);
CREATE INDEX patient_sessions_patient_idx ON patient_sessions (patient_id);
