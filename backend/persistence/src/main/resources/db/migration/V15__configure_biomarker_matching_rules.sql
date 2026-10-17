CREATE TABLE biomarker_ambiguous_aliases (
    normalized_alias VARCHAR(255) PRIMARY KEY,
    alias VARCHAR(255) NOT NULL,
    reason VARCHAR(40) NOT NULL,
    CONSTRAINT biomarker_ambiguous_alias_reason_check
        CHECK (reason = 'INSUFFICIENT_SPECIFICITY')
);

CREATE TABLE biomarker_ambiguous_alias_candidates (
    normalized_alias VARCHAR(255) NOT NULL
        REFERENCES biomarker_ambiguous_aliases(normalized_alias) ON DELETE CASCADE,
    biomarker_code VARCHAR(80) NOT NULL
        REFERENCES biomarkers(code) ON DELETE CASCADE,
    PRIMARY KEY (normalized_alias, biomarker_code)
);

CREATE TABLE biomarker_incompatible_context_markers (
    normalized_marker VARCHAR(100) PRIMARY KEY
);

-- Estos nombres no expresan si la tiroxina medida es libre o total. El catálogo inicial solo
-- conoce T4 libre, por lo que se conserva como candidata sin seleccionarla automáticamente.
INSERT INTO biomarker_ambiguous_aliases (normalized_alias, alias, reason)
VALUES
    ('T4', 'T4', 'INSUFFICIENT_SPECIFICITY'),
    ('TIROXINA', 'Tiroxina', 'INSUFFICIENT_SPECIFICITY');

INSERT INTO biomarker_ambiguous_alias_candidates (normalized_alias, biomarker_code)
VALUES
    ('T4', 'FREE_T4_SERUM_PLASMA'),
    ('TIROXINA', 'FREE_T4_SERUM_PLASMA');

-- El catálogo inicial contiene muestras de sangre, suero o plasma. Estos marcadores permiten
-- detectar de forma configurable que el nombre original declara una muestra de orina.
INSERT INTO biomarker_incompatible_context_markers (normalized_marker)
VALUES
    ('EN ORINA'),
    ('ORINA'),
    ('URINARIA'),
    ('URINARIO');

-- Alias frecuentes que sí identifican inequívocamente a los biomarcadores lipídicos elegidos.
INSERT INTO biomarker_aliases (biomarker_code, alias, normalized_alias)
VALUES
    ('TOTAL_CHOLESTEROL_SERUM_PLASMA', 'Colesterol', 'COLESTEROL'),
    ('HDL_CHOLESTEROL_SERUM_PLASMA', 'HDL', 'HDL'),
    ('LDL_CHOLESTEROL_SERUM_PLASMA', 'LDL', 'LDL');
