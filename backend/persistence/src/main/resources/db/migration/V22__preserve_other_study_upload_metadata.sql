-- La identidad de la carga no cambia al corregir los datos visibles del estudio.
ALTER TABLE other_studies
    ADD COLUMN upload_study_date DATE,
    ADD COLUMN upload_category VARCHAR(30);

UPDATE other_studies
SET upload_study_date = study_date, upload_category = category;

ALTER TABLE other_studies
    ADD CONSTRAINT other_studies_upload_metadata_pair_check CHECK (
        (upload_study_date IS NULL AND upload_category IS NULL)
        OR (upload_study_date IS NOT NULL AND upload_category IS NOT NULL));
