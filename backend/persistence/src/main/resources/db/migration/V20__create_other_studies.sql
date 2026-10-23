CREATE TABLE other_studies (
    id BIGSERIAL PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
    document_id BIGINT NOT NULL UNIQUE,
    name VARCHAR(255) NOT NULL CHECK (length(trim(name)) > 0),
    idempotency_key UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT other_studies_document_owner_fk
        FOREIGN KEY (document_id, patient_id)
        REFERENCES analysis_documents(id, patient_id)
        ON DELETE CASCADE,
    CONSTRAINT other_studies_idempotency_unique UNIQUE (patient_id, idempotency_key)
);
