ALTER TABLE blood_analysis_results
    ADD COLUMN classification_reason VARCHAR(40);

UPDATE blood_analysis_results
SET classification_reason = CASE
    WHEN classification = 'BELOW_RANGE' THEN 'VALUE_BELOW_MINIMUM'
    WHEN classification = 'WITHIN_RANGE' THEN 'VALUE_WITHIN_RANGE'
    WHEN classification = 'ABOVE_RANGE' THEN 'VALUE_ABOVE_MAXIMUM'
    WHEN value_type = 'QUALITATIVE' THEN 'NON_NUMERIC_VALUE'
    WHEN value_type = 'NUMERIC_BOUND' THEN 'BOUNDED_VALUE'
    WHEN value_type = 'UNKNOWN' THEN 'UNPARSABLE_VALUE'
    WHEN reference_minimum IS NULL
        AND reference_maximum IS NULL
        AND reference_original_text IS NULL THEN 'MISSING_REFERENCE_RANGE'
    WHEN reference_minimum IS NULL
        AND reference_maximum IS NULL THEN 'UNPARSABLE_REFERENCE_RANGE'
    ELSE 'UNPARSABLE_VALUE'
END;

ALTER TABLE blood_analysis_results
    ALTER COLUMN classification_reason SET NOT NULL,
    ADD CONSTRAINT blood_analysis_results_classification_reason_check
        CHECK (classification_reason IN (
            'VALUE_BELOW_MINIMUM',
            'VALUE_WITHIN_RANGE',
            'VALUE_ABOVE_MAXIMUM',
            'AMBIGUOUS_REFERENCE_RANGE',
            'MISSING_REFERENCE_RANGE',
            'NON_NUMERIC_VALUE',
            'BOUNDED_VALUE',
            'UNPARSABLE_VALUE',
            'UNPARSABLE_REFERENCE_RANGE'
        )),
    ADD CONSTRAINT blood_analysis_results_classification_consistency_check
        CHECK (
            (classification = 'BELOW_RANGE' AND classification_reason = 'VALUE_BELOW_MINIMUM')
            OR (classification = 'WITHIN_RANGE' AND classification_reason = 'VALUE_WITHIN_RANGE')
            OR (classification = 'ABOVE_RANGE' AND classification_reason = 'VALUE_ABOVE_MAXIMUM')
            OR (classification = 'UNCLASSIFIED' AND classification_reason IN (
                'AMBIGUOUS_REFERENCE_RANGE',
                'MISSING_REFERENCE_RANGE',
                'NON_NUMERIC_VALUE',
                'BOUNDED_VALUE',
                'UNPARSABLE_VALUE',
                'UNPARSABLE_REFERENCE_RANGE'
            ))
        );
