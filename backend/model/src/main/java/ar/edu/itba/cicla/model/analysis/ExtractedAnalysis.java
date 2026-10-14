package ar.edu.itba.cicla.model.analysis;

import java.time.LocalDate;
import java.util.List;
import java.util.Objects;

/**
 * Datos que la extracción automática obtuvo de un informe, todavía sin revisar por la paciente.
 * {@code analysisDate} es {@code null} si no se pudo identificar.
 */
public record ExtractedAnalysis(LocalDate analysisDate, ExtractionStatus status, List<NewAnalysisResult> results) {
    public ExtractedAnalysis {
        Objects.requireNonNull(status, "status");
        results = List.copyOf(Objects.requireNonNull(results, "results"));
        if (status == ExtractionStatus.FAILED && !results.isEmpty()) {
            throw new IllegalArgumentException("a failed extraction has no results");
        }
    }

    public static ExtractedAnalysis failed() {
        return new ExtractedAnalysis(null, ExtractionStatus.FAILED, List.of());
    }
}
