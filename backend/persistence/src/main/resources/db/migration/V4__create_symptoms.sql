CREATE TABLE symptoms (
    id BIGSERIAL PRIMARY KEY,
    patient_id BIGINT NOT NULL REFERENCES patients (id),
    symptom_date DATE NOT NULL,
    symptom VARCHAR(100) NOT NULL CHECK (length(trim(symptom)) > 0),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX symptoms_patient_date_idx ON symptoms (patient_id, symptom_date DESC, id DESC);
