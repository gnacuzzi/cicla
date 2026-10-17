ALTER TABLE blood_analysis_results
    ADD COLUMN association_status VARCHAR(20),
    ADD COLUMN association_reason VARCHAR(40);

UPDATE blood_analysis_results
SET association_status = CASE WHEN biomarker_code IS NULL THEN 'UNMATCHED' ELSE 'MATCHED' END,
    association_reason = CASE
        WHEN biomarker_code IS NULL THEN 'NO_CATALOG_MATCH'
        ELSE 'NORMALIZED_ALIAS_AND_UNIT'
    END;

ALTER TABLE blood_analysis_results
    ALTER COLUMN association_status SET DEFAULT 'UNMATCHED',
    ALTER COLUMN association_status SET NOT NULL,
    ALTER COLUMN association_reason SET DEFAULT 'NO_CATALOG_MATCH',
    ALTER COLUMN association_reason SET NOT NULL,
    ADD CONSTRAINT blood_analysis_results_association_status_check
        CHECK (association_status IN ('MATCHED', 'AMBIGUOUS', 'UNMATCHED')),
    ADD CONSTRAINT blood_analysis_results_association_reason_check
        CHECK (association_reason IN (
            'EXACT_ALIAS_AND_UNIT',
            'NORMALIZED_ALIAS_AND_UNIT',
            'ALIAS_WITHOUT_UNIT',
            'MULTIPLE_CATALOG_MATCHES',
            'INSUFFICIENT_SPECIFICITY',
            'INCOMPATIBLE_UNIT',
            'INCOMPATIBLE_CONTEXT',
            'NO_CATALOG_MATCH'
        )),
    ADD CONSTRAINT blood_analysis_results_association_consistency_check
        CHECK (
            (association_status = 'MATCHED'
                AND biomarker_code IS NOT NULL
                AND association_reason IN (
                    'EXACT_ALIAS_AND_UNIT',
                    'NORMALIZED_ALIAS_AND_UNIT',
                    'ALIAS_WITHOUT_UNIT'
                ))
            OR (association_status = 'AMBIGUOUS'
                AND biomarker_code IS NULL
                AND association_reason IN (
                    'MULTIPLE_CATALOG_MATCHES',
                    'INSUFFICIENT_SPECIFICITY'
                ))
            OR (association_status = 'UNMATCHED'
                AND biomarker_code IS NULL
                AND association_reason IN (
                    'INCOMPATIBLE_UNIT',
                    'INCOMPATIBLE_CONTEXT',
                    'NO_CATALOG_MATCH'
                ))
        );

CREATE TABLE blood_analysis_result_biomarker_candidates (
    result_id BIGINT NOT NULL REFERENCES blood_analysis_results(id) ON DELETE CASCADE,
    biomarker_code VARCHAR(80) NOT NULL REFERENCES biomarkers(code) ON DELETE RESTRICT,
    PRIMARY KEY (result_id, biomarker_code)
);
