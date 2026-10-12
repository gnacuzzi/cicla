package ar.edu.itba.cicla.model.analysis;

import java.time.LocalDate;
import java.util.List;
import java.util.Objects;
import java.util.UUID;

public record NewBloodAnalysis(UUID idempotencyKey, NewAnalysisDocument document, LocalDate analysisDate,
                               ExtractionStatus extractionStatus,
                               List<NewAnalysisResult> results) {
    public NewBloodAnalysis {
        Objects.requireNonNull(idempotencyKey, "idempotencyKey");
        Objects.requireNonNull(document, "document");
        Objects.requireNonNull(extractionStatus, "extractionStatus");
        results = List.copyOf(Objects.requireNonNull(results, "results"));
    }
}
