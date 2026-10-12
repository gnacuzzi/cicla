package ar.edu.itba.cicla.model.analysis;

import java.time.LocalDate;
import java.util.List;
import java.util.Objects;

public record NewBloodAnalysis(NewAnalysisDocument document, LocalDate analysisDate,
                               ExtractionStatus extractionStatus,
                               List<NewAnalysisResult> results) {
    public NewBloodAnalysis {
        Objects.requireNonNull(document, "document");
        Objects.requireNonNull(extractionStatus, "extractionStatus");
        results = List.copyOf(Objects.requireNonNull(results, "results"));
    }
}

