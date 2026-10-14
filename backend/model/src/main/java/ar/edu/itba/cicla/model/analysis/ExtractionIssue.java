package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

/**
 * Advertencia de la extracción automática. {@code resultPosition} es la posición del resultado
 * señalado, o {@code null} si la advertencia se refiere al análisis.
 */
public record ExtractionIssue(Integer resultPosition, ExtractionIssueCode code) {
    public ExtractionIssue {
        Objects.requireNonNull(code, "code");
        if (code.concernsResult() != (resultPosition != null)) {
            throw new IllegalArgumentException(code + (code.concernsResult()
                    ? " requires a result position" : " must not have a result position"));
        }
        if (resultPosition != null && resultPosition < 0) {
            throw new IllegalArgumentException("resultPosition must not be negative");
        }
    }

    public static ExtractionIssue forResult(int position, ExtractionIssueCode code) {
        return new ExtractionIssue(position, code);
    }

    public static ExtractionIssue forAnalysis(ExtractionIssueCode code) {
        return new ExtractionIssue(null, code);
    }
}
