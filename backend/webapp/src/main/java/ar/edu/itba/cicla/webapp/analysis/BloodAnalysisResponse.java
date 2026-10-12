package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import java.time.LocalDate;
import java.util.List;

public record BloodAnalysisResponse(long id, String status, String extractionStatus, LocalDate analysisDate,
                                    DocumentResponse document, List<ResultResponse> results,
                                    List<ExtractionIssueResponse> extractionIssues) {
    public static BloodAnalysisResponse from(BloodAnalysis analysis) {
        // Las advertencias de extracción todavía no se persisten; se incorporan con SCRUM-40.
        return new BloodAnalysisResponse(analysis.id(), analysis.status().name(),
                analysis.extractionStatus().name(), analysis.analysisDate(),
                DocumentResponse.from(analysis.document()),
                analysis.results().stream().map(ResultResponse::from).toList(), List.of());
    }

    public record DocumentResponse(long id, String fileName, String contentType, long sizeBytes) {
        static DocumentResponse from(AnalysisDocumentMetadata document) {
            return new DocumentResponse(document.id(), document.fileName(), document.contentType(),
                    document.sizeBytes());
        }
    }

    public record ResultResponse(long id, String originalName, String value, String valueType, String unit,
                                 ReferenceRangeResponse referenceRange, String classification) {
        static ResultResponse from(AnalysisResult result) {
            return new ResultResponse(result.id(), result.originalName(), result.value(),
                    result.valueType().name(), result.unit(), ReferenceRangeResponse.from(result.referenceRange()),
                    result.classification().name());
        }
    }

    public record ReferenceRangeResponse(String minimum, String maximum, String originalText) {
        static ReferenceRangeResponse from(ReferenceRange range) {
            return range == null ? null
                    : new ReferenceRangeResponse(range.minimum(), range.maximum(), range.originalText());
        }
    }

    public record ExtractionIssueResponse(Long resultId, String field, String code, String message) {}
}
