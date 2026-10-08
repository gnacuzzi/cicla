ALTER TABLE menstrual_periods
    ADD COLUMN duration_days INTEGER NOT NULL DEFAULT 5
    CHECK (duration_days > 0);
