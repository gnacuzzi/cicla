ALTER TABLE blood_analyses
    ADD COLUMN version BIGINT NOT NULL DEFAULT 0,
    ADD CONSTRAINT blood_analyses_version_nonnegative CHECK (version >= 0);
