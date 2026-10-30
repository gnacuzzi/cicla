package ar.edu.itba.cicla.model.analysis;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Objects;

/** {@code extractionIssues} solo tiene advertencias mientras el análisis está pendiente de revisión. */
public record BloodAnalysis(long id, long patientId, AnalysisDocumentMetadata document,
                            AnalysisStatus status, ExtractionStatus extractionStatus,
                            LocalDate analysisDate, List<AnalysisResult> results,
                            List<ExtractionIssue> extractionIssues,
                            long version, Instant createdAt, Instant updatedAt, Instant confirmedAt) {
    public BloodAnalysis {
        Objects.requireNonNull(document, "document");
        Objects.requireNonNull(status, "status");
        Objects.requireNonNull(extractionStatus, "extractionStatus");
        results = List.copyOf(Objects.requireNonNull(results, "results"));
        extractionIssues = List.copyOf(Objects.requireNonNull(extractionIssues, "extractionIssues"));
        Objects.requireNonNull(createdAt, "createdAt");
        Objects.requireNonNull(updatedAt, "updatedAt");
        if (version < 0) throw new IllegalArgumentException("version must not be negative");
    }

    public BloodAnalysis(long id, long patientId, AnalysisDocumentMetadata document,
                         AnalysisStatus status, ExtractionStatus extractionStatus,
                         LocalDate analysisDate, List<AnalysisResult> results,
                         List<ExtractionIssue> extractionIssues,
                         Instant createdAt, Instant updatedAt, Instant confirmedAt) {
        this(id, patientId, document, status, extractionStatus, analysisDate, results,
                extractionIssues, 0, createdAt, updatedAt, confirmedAt);
    }
}
