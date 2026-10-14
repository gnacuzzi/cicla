ALTER TABLE blood_analysis_results
    DROP CONSTRAINT blood_analysis_results_value_type_check;

ALTER TABLE blood_analysis_results
    ADD CONSTRAINT blood_analysis_results_value_type_check
        CHECK (value_type IN ('NUMERIC', 'NUMERIC_BOUND', 'QUALITATIVE', 'UNKNOWN'));
