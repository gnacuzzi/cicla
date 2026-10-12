CREATE TABLE analysis_documents (
    id BIGSERIAL PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
    original_file_name VARCHAR(255) NOT NULL,
    content_type VARCHAR(100) NOT NULL,
    size_bytes BIGINT NOT NULL,
    sha256 CHAR(64) NOT NULL,
    content BYTEA NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT analysis_documents_pdf_type CHECK (content_type = 'application/pdf'),
    CONSTRAINT analysis_documents_size_check CHECK (size_bytes BETWEEN 1 AND 10485760),
    CONSTRAINT analysis_documents_size_matches CHECK (size_bytes = octet_length(content)),
    CONSTRAINT analysis_documents_patient_unique UNIQUE (id, patient_id)
);

CREATE TABLE blood_analyses (
    id BIGSERIAL PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
    document_id BIGINT NOT NULL UNIQUE,
    status VARCHAR(30) NOT NULL DEFAULT 'PENDING_REVIEW',
    extraction_status VARCHAR(30) NOT NULL,
    analysis_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    confirmed_at TIMESTAMPTZ,
    CONSTRAINT blood_analyses_document_owner_fk
        FOREIGN KEY (document_id, patient_id)
        REFERENCES analysis_documents(id, patient_id)
        ON DELETE CASCADE,
    CONSTRAINT blood_analyses_status_check
        CHECK (status IN ('PENDING_REVIEW', 'CONFIRMED')),
    CONSTRAINT blood_analyses_extraction_status_check
        CHECK (extraction_status IN ('COMPLETED', 'PARTIAL', 'FAILED')),
    CONSTRAINT blood_analyses_confirmation_check
        CHECK ((status = 'PENDING_REVIEW' AND confirmed_at IS NULL)
            OR (status = 'CONFIRMED' AND confirmed_at IS NOT NULL)),
    CONSTRAINT blood_analyses_patient_unique UNIQUE (id, patient_id)
);

CREATE TABLE blood_analysis_results (
    id BIGSERIAL PRIMARY KEY,
    analysis_id BIGINT NOT NULL REFERENCES blood_analyses(id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    original_name VARCHAR(255),
    value_text VARCHAR(255),
    value_type VARCHAR(30) NOT NULL DEFAULT 'UNKNOWN',
    unit VARCHAR(100),
    reference_minimum VARCHAR(100),
    reference_maximum VARCHAR(100),
    reference_original_text VARCHAR(500),
    classification VARCHAR(30) NOT NULL DEFAULT 'UNCLASSIFIED',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT blood_analysis_results_position_check CHECK (position >= 0),
    CONSTRAINT blood_analysis_results_position_unique UNIQUE (analysis_id, position),
    CONSTRAINT blood_analysis_results_value_type_check
        CHECK (value_type IN ('NUMERIC', 'QUALITATIVE', 'UNKNOWN')),
    CONSTRAINT blood_analysis_results_classification_check
        CHECK (classification IN ('BELOW_RANGE', 'WITHIN_RANGE', 'ABOVE_RANGE', 'UNCLASSIFIED'))
);

CREATE INDEX blood_analyses_patient_status_idx
    ON blood_analyses(patient_id, status, analysis_date DESC, id DESC);
CREATE INDEX blood_analysis_results_analysis_idx
    ON blood_analysis_results(analysis_id, position);
