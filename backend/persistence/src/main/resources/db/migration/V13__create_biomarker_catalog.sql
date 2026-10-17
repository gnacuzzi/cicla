CREATE TABLE biomarkers (
    code VARCHAR(80) PRIMARY KEY,
    display_name VARCHAR(100) NOT NULL,
    terminology_system VARCHAR(100) NOT NULL DEFAULT 'http://loinc.org',
    loinc_code VARCHAR(20) NOT NULL,
    loinc_version VARCHAR(20) NOT NULL,
    loinc_name VARCHAR(255) NOT NULL,
    property VARCHAR(30) NOT NULL,
    system VARCHAR(30) NOT NULL,
    scale VARCHAR(30) NOT NULL,
    method VARCHAR(100),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT biomarkers_loinc_version_unique UNIQUE (loinc_code, loinc_version)
);

CREATE TABLE biomarker_aliases (
    biomarker_code VARCHAR(80) NOT NULL REFERENCES biomarkers(code) ON DELETE CASCADE,
    alias VARCHAR(255) NOT NULL,
    normalized_alias VARCHAR(255) NOT NULL,
    PRIMARY KEY (biomarker_code, normalized_alias)
);

CREATE INDEX biomarker_aliases_normalized_idx
    ON biomarker_aliases(normalized_alias);

CREATE TABLE biomarker_units (
    biomarker_code VARCHAR(80) NOT NULL REFERENCES biomarkers(code) ON DELETE CASCADE,
    unit_alias VARCHAR(100) NOT NULL,
    normalized_unit VARCHAR(100) NOT NULL,
    unit_key VARCHAR(100) NOT NULL,
    PRIMARY KEY (biomarker_code, unit_alias)
);

CREATE INDEX biomarker_units_alias_idx
    ON biomarker_units(unit_alias);

ALTER TABLE blood_analysis_results
    ADD COLUMN biomarker_code VARCHAR(80)
        REFERENCES biomarkers(code) ON DELETE RESTRICT;

CREATE INDEX blood_analysis_results_biomarker_idx
    ON blood_analysis_results(biomarker_code, analysis_id);

INSERT INTO biomarkers
    (code, display_name, loinc_code, loinc_version, loinc_name, property, system, scale)
VALUES
    ('TSH_SERUM_PLASMA', 'TSH', '3016-3', '2.83',
     'Thyrotropin [Units/volume] in Serum or Plasma', 'ACnc', 'Ser/Plas', 'Qn'),
    ('FREE_T4_SERUM_PLASMA', 'T4 libre', '3024-7', '2.83',
     'Thyroxine (T4) free [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('ESTRADIOL_SERUM_PLASMA', 'Estradiol', '2243-4', '2.83',
     'Estradiol (E2) [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('GLUCOSE_SERUM_PLASMA', 'Glucosa', '2345-7', '2.83',
     'Glucose [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('HEMOGLOBIN_BLOOD', 'Hemoglobina', '718-7', '2.83',
     'Hemoglobin [Mass/volume] in Blood', 'MCnc', 'Bld', 'Qn'),
    ('CREATININE_SERUM_PLASMA', 'Creatinina', '2160-0', '2.83',
     'Creatinine [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('TOTAL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol total', '2093-3', '2.83',
     'Cholesterol [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol HDL', '2085-9', '2.83',
     'Cholesterol in HDL [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol LDL', '2089-1', '2.83',
     'Cholesterol in LDL [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn'),
    ('TRIGLYCERIDES_SERUM_PLASMA', 'Trigliceridos', '2571-8', '2.83',
     'Triglyceride [Mass/volume] in Serum or Plasma', 'MCnc', 'Ser/Plas', 'Qn');

INSERT INTO biomarker_aliases (biomarker_code, alias, normalized_alias)
VALUES
    ('TSH_SERUM_PLASMA', 'TSH', 'TSH'),
    ('TSH_SERUM_PLASMA', 'TSH - Tirotrofina', 'TSH TIROTROFINA'),
    ('TSH_SERUM_PLASMA', 'Tirotrofina', 'TIROTROFINA'),
    ('FREE_T4_SERUM_PLASMA', 'T4L', 'T4L'),
    ('FREE_T4_SERUM_PLASMA', 'T4 libre', 'T4 LIBRE'),
    ('FREE_T4_SERUM_PLASMA', 'Tiroxina libre', 'TIROXINA LIBRE'),
    ('FREE_T4_SERUM_PLASMA', 'T4L-TIROXINA LIBRE', 'T4L TIROXINA LIBRE'),
    ('ESTRADIOL_SERUM_PLASMA', 'Estradiol', 'ESTRADIOL'),
    ('ESTRADIOL_SERUM_PLASMA', 'E2', 'E2'),
    ('ESTRADIOL_SERUM_PLASMA', '17 beta estradiol', '17 BETA ESTRADIOL'),
    ('GLUCOSE_SERUM_PLASMA', 'Glucemia', 'GLUCEMIA'),
    ('GLUCOSE_SERUM_PLASMA', 'Glucosa', 'GLUCOSA'),
    ('GLUCOSE_SERUM_PLASMA', 'Glucosa en sangre', 'GLUCOSA EN SANGRE'),
    ('HEMOGLOBIN_BLOOD', 'Hemoglobina', 'HEMOGLOBINA'),
    ('HEMOGLOBIN_BLOOD', 'Dosaje de hemoglobina', 'DOSAJE DE HEMOGLOBINA'),
    ('HEMOGLOBIN_BLOOD', 'HGB', 'HGB'),
    ('HEMOGLOBIN_BLOOD', 'HB', 'HB'),
    ('CREATININE_SERUM_PLASMA', 'Creatinina', 'CREATININA'),
    ('CREATININE_SERUM_PLASMA', 'Creatininemia', 'CREATININEMIA'),
    ('CREATININE_SERUM_PLASMA', 'Creatinina en sangre', 'CREATININA EN SANGRE'),
    ('TOTAL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol total', 'COLESTEROL TOTAL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'HDL colesterol', 'HDL COLESTEROL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol HDL', 'COLESTEROL HDL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'HDL-C', 'HDL C'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol LDL', 'COLESTEROL LDL'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'LDL colesterol', 'LDL COLESTEROL'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'LDL-C', 'LDL C'),
    ('TRIGLYCERIDES_SERUM_PLASMA', 'Trigliceridos', 'TRIGLICERIDOS'),
    ('TRIGLYCERIDES_SERUM_PLASMA', 'Trigliceridemia', 'TRIGLICERIDEMIA');

INSERT INTO biomarker_units (biomarker_code, unit_alias, normalized_unit, unit_key)
VALUES
    ('TSH_SERUM_PLASMA', 'm[IU]/L', 'm[IU]/L', 'm[IU]/L'),
    ('TSH_SERUM_PLASMA', 'uUI/mL', 'm[IU]/L', 'm[IU]/L'),
    ('TSH_SERUM_PLASMA', 'µUI/mL', 'm[IU]/L', 'm[IU]/L'),
    ('TSH_SERUM_PLASMA', 'mcUI/mL', 'm[IU]/L', 'm[IU]/L'),
    ('TSH_SERUM_PLASMA', 'mUI/L', 'm[IU]/L', 'm[IU]/L'),
    ('FREE_T4_SERUM_PLASMA', 'ng/dL', 'ng/dL', 'ng/dL'),
    ('FREE_T4_SERUM_PLASMA', 'ng/dl', 'ng/dL', 'ng/dL'),
    ('ESTRADIOL_SERUM_PLASMA', 'pg/mL', 'pg/mL', 'pg/mL'),
    ('ESTRADIOL_SERUM_PLASMA', 'pg/ml', 'pg/mL', 'pg/mL'),
    ('GLUCOSE_SERUM_PLASMA', 'mg/dL', 'mg/dL', 'mg/dL'),
    ('GLUCOSE_SERUM_PLASMA', 'mg/dl', 'mg/dL', 'mg/dL'),
    ('GLUCOSE_SERUM_PLASMA', 'mg / dL', 'mg/dL', 'mg/dL'),
    ('HEMOGLOBIN_BLOOD', 'g/dL', 'g/dL', 'g/dL'),
    ('HEMOGLOBIN_BLOOD', 'g/dl', 'g/dL', 'g/dL'),
    ('HEMOGLOBIN_BLOOD', 'g / dL', 'g/dL', 'g/dL'),
    ('CREATININE_SERUM_PLASMA', 'mg/dL', 'mg/dL', 'mg/dL'),
    ('CREATININE_SERUM_PLASMA', 'mg/dl', 'mg/dL', 'mg/dL'),
    ('CREATININE_SERUM_PLASMA', 'mg / dL', 'mg/dL', 'mg/dL'),
    ('TOTAL_CHOLESTEROL_SERUM_PLASMA', 'mg/dL', 'mg/dL', 'mg/dL'),
    ('TOTAL_CHOLESTEROL_SERUM_PLASMA', 'mg/dl', 'mg/dL', 'mg/dL'),
    ('TOTAL_CHOLESTEROL_SERUM_PLASMA', 'mg / dL', 'mg/dL', 'mg/dL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'mg/dL', 'mg/dL', 'mg/dL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'mg/dl', 'mg/dL', 'mg/dL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'mg / dL', 'mg/dL', 'mg/dL'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'mg/dL', 'mg/dL', 'mg/dL'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'mg/dl', 'mg/dL', 'mg/dL'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'mg / dL', 'mg/dL', 'mg/dL'),
    ('TRIGLYCERIDES_SERUM_PLASMA', 'mg/dL', 'mg/dL', 'mg/dL'),
    ('TRIGLYCERIDES_SERUM_PLASMA', 'mg/dl', 'mg/dL', 'mg/dL'),
    ('TRIGLYCERIDES_SERUM_PLASMA', 'mg / dL', 'mg/dL', 'mg/dL');
