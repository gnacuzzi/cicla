package ar.edu.itba.cicla.model.analysis;

/** Forma del valor de un resultado (contrato, sección 3.2). */
public enum AnalysisValueType {
    NUMERIC,
    /** Número acotado por un comparador ("<5", "Mayor de 90"): no es una medición exacta. */
    NUMERIC_BOUND,
    QUALITATIVE,
    UNKNOWN
}
