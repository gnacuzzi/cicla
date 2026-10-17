package ar.edu.itba.cicla.model.analysis;

import java.time.LocalDate;
import java.util.Objects;

/** Medición confirmada asociada de forma inequívoca a un biomarcador. */
public record BiomarkerMeasurement(LocalDate analysisDate, AnalysisResult result,
                                   AnalysisDocumentMetadata document) {
    public BiomarkerMeasurement {
        Objects.requireNonNull(result, "result");
        Objects.requireNonNull(document, "document");
    }
}
