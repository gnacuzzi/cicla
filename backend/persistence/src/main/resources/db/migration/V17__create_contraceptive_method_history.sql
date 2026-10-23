CREATE TABLE contraceptive_methods (
    code VARCHAR(40) PRIMARY KEY,
    display_name VARCHAR(100) NOT NULL UNIQUE,
    display_order SMALLINT NOT NULL UNIQUE CHECK (display_order >= 0),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT contraceptive_methods_name_not_blank CHECK (length(btrim(display_name)) > 0)
);

INSERT INTO contraceptive_methods (code, display_name, display_order)
VALUES
    ('PILL', 'Pastillas', 1),
    ('VAGINAL_RING', 'Anillo vaginal', 2),
    ('IUD', 'DIU', 3),
    ('CONDOM', 'Preservativo', 4),
    ('IMPLANT', 'Implante', 5),
    ('INJECTION', 'Inyectable', 6),
    ('PATCH', 'Parche', 7),
    ('NONE', 'No uso anticonceptivos', 8),
    ('OTHER', 'Otro', 9);

CREATE TABLE patient_contraceptive_history (
    id BIGSERIAL PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patients(id),
    method_code VARCHAR(40) NOT NULL REFERENCES contraceptive_methods(code),
    custom_method VARCHAR(100),
    selected_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at TIMESTAMP WITH TIME ZONE,
    CONSTRAINT patient_contraceptive_history_dates_check
        CHECK (ended_at IS NULL OR ended_at >= selected_at),
    CONSTRAINT patient_contraceptive_history_custom_method_check
        CHECK (
            (method_code = 'OTHER' AND custom_method IS NOT NULL
                AND custom_method ~ '[^[:space:]]'
                AND custom_method !~ '^[[:space:]]|[[:space:]]$')
            OR (method_code <> 'OTHER' AND custom_method IS NULL)
        )
);

CREATE UNIQUE INDEX patient_contraceptive_history_current_unique
    ON patient_contraceptive_history(patient_id) WHERE ended_at IS NULL;

CREATE INDEX patient_contraceptive_history_patient_date_idx
    ON patient_contraceptive_history(patient_id, selected_at DESC, id DESC);
