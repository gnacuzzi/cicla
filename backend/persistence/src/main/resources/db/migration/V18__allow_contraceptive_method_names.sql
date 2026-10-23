UPDATE contraceptive_methods SET active = FALSE WHERE code = 'CONDOM';

ALTER TABLE patient_contraceptive_history
    DROP CONSTRAINT patient_contraceptive_history_custom_method_check;

ALTER TABLE patient_contraceptive_history
    RENAME COLUMN custom_method TO method_name;

ALTER TABLE patient_contraceptive_history
    ADD CONSTRAINT patient_contraceptive_history_method_name_check
        CHECK (
            (method_code <> 'OTHER' OR method_name IS NOT NULL)
            AND (method_code <> 'NONE' OR method_name IS NULL)
            AND (method_name IS NULL OR (
                method_name ~ '[^[:space:]]'
                AND method_name !~ '^[[:space:]]|[[:space:]]$'
            ))
        );
