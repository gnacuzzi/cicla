-- Supports the history's start_date DESC / id DESC top-three selection and upper date bound.
CREATE INDEX menstrual_periods_patient_start_idx
    ON menstrual_periods (patient_id, start_date DESC, id DESC);
