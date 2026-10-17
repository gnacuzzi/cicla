package ar.edu.itba.cicla.model.analysis;

/** Motivo estable por el que una medición no puede incorporarse a un gráfico. */
public enum PlotExclusionReason {
    AMBIGUOUS_ASSOCIATION,
    UNMATCHED_BIOMARKER,
    MISSING_ANALYSIS_DATE,
    MISSING_UNIT,
    UNSUPPORTED_UNIT,
    NON_NUMERIC_VALUE,
    BOUNDED_VALUE,
    INVALID_NUMERIC_VALUE
}
