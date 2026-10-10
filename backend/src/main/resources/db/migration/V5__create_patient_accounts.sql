CREATE SEQUENCE patients_id_seq OWNED BY patients.id;
SELECT setval('patients_id_seq', COALESCE((SELECT MAX(id) FROM patients), 0) + 1, false);
ALTER TABLE patients ALTER COLUMN id SET DEFAULT nextval('patients_id_seq');
ALTER TABLE patients ADD COLUMN birth_date DATE;

CREATE TABLE patient_accounts (
    patient_id BIGINT PRIMARY KEY REFERENCES patients(id),
    email VARCHAR(254) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    email_verified_at TIMESTAMP WITH TIME ZONE,
    CONSTRAINT patient_accounts_email_unique UNIQUE (email),
    CONSTRAINT patient_accounts_email_normalized CHECK (email = lower(btrim(email)))
);
