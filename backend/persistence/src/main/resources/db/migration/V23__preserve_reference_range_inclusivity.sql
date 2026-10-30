ALTER TABLE blood_analysis_results
    ADD COLUMN reference_minimum_inclusive BOOLEAN,
    ADD COLUMN reference_maximum_inclusive BOOLEAN,
    ADD CONSTRAINT blood_analysis_results_minimum_inclusivity_check
        CHECK (reference_minimum IS NOT NULL OR reference_minimum_inclusive IS NULL),
    ADD CONSTRAINT blood_analysis_results_maximum_inclusivity_check
        CHECK (reference_maximum IS NOT NULL OR reference_maximum_inclusive IS NULL);

-- Los registros históricos permanecen NULL: no es seguro inferir ni recalcular
-- automáticamente la semántica que el parser anterior descartó.
