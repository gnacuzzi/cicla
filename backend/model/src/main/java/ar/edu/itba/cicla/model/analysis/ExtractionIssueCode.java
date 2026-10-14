package ar.edu.itba.cicla.model.analysis;

/** Advertencias de la extracción automática (contrato, sección 3.4). */
public enum ExtractionIssueCode {
    UNIT_NOT_EXTRACTED(true),
    RANGE_NOT_EXTRACTED(true),
    DATE_NOT_EXTRACTED(false),
    DATE_REVIEW_REQUIRED(false);

    private final boolean concernsResult;

    ExtractionIssueCode(boolean concernsResult) {
        this.concernsResult = concernsResult;
    }

    /** Si la advertencia señala un resultado; si no, se refiere al análisis (su fecha). */
    public boolean concernsResult() {
        return concernsResult;
    }
}
