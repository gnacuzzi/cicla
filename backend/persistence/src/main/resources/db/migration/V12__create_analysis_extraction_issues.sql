-- Advertencias de la extracción automática de un análisis pendiente (contrato, sección 3.4).
-- Las de un resultado lo señalan por su posición; las del análisis (su fecha) no tienen posición.
CREATE TABLE blood_analysis_extraction_issues (
    id BIGSERIAL PRIMARY KEY,
    analysis_id BIGINT NOT NULL REFERENCES blood_analyses(id) ON DELETE CASCADE,
    result_position INTEGER,
    code VARCHAR(40) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Si se reemplazan los resultados, sus advertencias se eliminan con ellos.
    CONSTRAINT blood_analysis_extraction_issues_result_fk
        FOREIGN KEY (analysis_id, result_position)
        REFERENCES blood_analysis_results (analysis_id, position) ON DELETE CASCADE,
    CONSTRAINT blood_analysis_extraction_issues_code_check
        CHECK (code IN ('UNIT_NOT_EXTRACTED', 'RANGE_NOT_EXTRACTED', 'DATE_NOT_EXTRACTED', 'DATE_REVIEW_REQUIRED')),
    CONSTRAINT blood_analysis_extraction_issues_position_check
        CHECK ((code IN ('UNIT_NOT_EXTRACTED', 'RANGE_NOT_EXTRACTED')) = (result_position IS NOT NULL)),
    CONSTRAINT blood_analysis_extraction_issues_unique
        UNIQUE NULLS NOT DISTINCT (analysis_id, result_position, code)
);
