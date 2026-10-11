CREATE TABLE patient_email_verifications (
    patient_id BIGINT PRIMARY KEY REFERENCES patient_accounts(patient_id) ON DELETE CASCADE,
    token_hash CHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    consumed_at TIMESTAMP WITH TIME ZONE,
    CONSTRAINT verification_expiry_valid CHECK (expires_at > created_at)
);
