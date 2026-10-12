-- Idempotencia de la carga: un reintento con la misma clave devuelve el análisis original.
ALTER TABLE blood_analyses ADD COLUMN idempotency_key UUID;
UPDATE blood_analyses SET idempotency_key = gen_random_uuid() WHERE idempotency_key IS NULL;
ALTER TABLE blood_analyses ALTER COLUMN idempotency_key SET NOT NULL;
ALTER TABLE blood_analyses
    ADD CONSTRAINT blood_analyses_idempotency_unique UNIQUE (patient_id, idempotency_key);
