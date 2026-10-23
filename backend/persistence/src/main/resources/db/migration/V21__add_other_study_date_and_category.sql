-- Las filas de HU15.1 conservan sus datos sin inventar fecha ni categoría.
ALTER TABLE other_studies
    ADD COLUMN study_date DATE,
    ADD COLUMN category VARCHAR(30),
    ADD CONSTRAINT other_studies_category_check CHECK (
        category IN ('ULTRASOUND', 'MAMMOGRAPHY', 'PAP_SMEAR', 'COLPOSCOPY',
                     'MRI', 'CT_SCAN', 'X_RAY', 'OTHER')),
    ADD CONSTRAINT other_studies_metadata_pair_check CHECK (
        (study_date IS NULL AND category IS NULL)
        OR (study_date IS NOT NULL AND category IS NOT NULL));

CREATE INDEX other_studies_patient_date_idx
    ON other_studies(patient_id, study_date DESC NULLS LAST, created_at DESC, id DESC);
