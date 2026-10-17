package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

public record BloodAnalysisResponse(long id, String status, String extractionStatus, LocalDate analysisDate,
                                    DocumentResponse document, List<ResultResponse> results,
                                    List<ExtractionIssueResponse> extractionIssues) {
    public static BloodAnalysisResponse from(BloodAnalysis analysis) {
        Map<Integer, Long> resultIds = analysis.results().stream()
                .collect(Collectors.toMap(AnalysisResult::position, AnalysisResult::id));
        return new BloodAnalysisResponse(analysis.id(), analysis.status().name(),
                analysis.extractionStatus().name(), analysis.analysisDate(),
                DocumentResponse.from(analysis.document()),
                analysis.results().stream().map(ResultResponse::from).toList(),
                analysis.extractionIssues().stream().map(issue -> ExtractionIssueResponse.from(issue, resultIds))
                        .toList());
    }

    public record DocumentResponse(long id, String fileName, String contentType, long sizeBytes) {
        static DocumentResponse from(AnalysisDocumentMetadata document) {
            return new DocumentResponse(document.id(), document.fileName(), document.contentType(),
                    document.sizeBytes());
        }
    }

    public record ResultResponse(long id, String originalName, String value, String valueType, String unit,
                                 ReferenceRangeResponse referenceRange, String classification,
                                 String classificationReason,
                                 AssociationResponse association) {
        static ResultResponse from(AnalysisResult result) {
            return new ResultResponse(result.id(), result.originalName(), result.value(),
                    result.valueType().name(), result.unit(), ReferenceRangeResponse.from(result.referenceRange()),
                    result.classification().name(), result.classificationReason().name(),
                    AssociationResponse.from(result.association()));
        }
    }

    public record AssociationResponse(String status, String reason, String biomarkerCode,
                                      List<String> candidateCodes) {
        static AssociationResponse from(BiomarkerAssociation association) {
            return new AssociationResponse(association.status().name(), association.reason().name(),
                    association.biomarkerCode(), association.candidateCodes());
        }
    }

    public record ReferenceRangeResponse(String minimum, String maximum, String originalText) {
        static ReferenceRangeResponse from(ReferenceRange range) {
            return range == null ? null
                    : new ReferenceRangeResponse(range.minimum(), range.maximum(), range.originalText());
        }
    }

    /** La aplicación decide su comportamiento por {@code code}; {@code message} solo se muestra. */
    public record ExtractionIssueResponse(Long resultId, String field, String code, String message) {
        // Las advertencias de un resultado se guardan por posición; la respuesta usa su identificador.
        static ExtractionIssueResponse from(ExtractionIssue issue, Map<Integer, Long> resultIds) {
            Long resultId = issue.resultPosition() == null ? null : resultIds.get(issue.resultPosition());
            return new ExtractionIssueResponse(resultId, field(issue.code()), issue.code().name(),
                    message(issue.code()));
        }

        private static String field(ExtractionIssueCode code) {
            return switch (code) {
                case UNIT_NOT_EXTRACTED -> "unit";
                case RANGE_NOT_EXTRACTED -> "referenceRange";
                case DATE_NOT_EXTRACTED, DATE_REVIEW_REQUIRED -> "analysisDate";
            };
        }

        private static String message(ExtractionIssueCode code) {
            return switch (code) {
                case UNIT_NOT_EXTRACTED -> "No se pudo identificar la unidad. Revisala en el documento.";
                case RANGE_NOT_EXTRACTED -> "No se pudo identificar el rango de referencia. Revisalo en el documento.";
                case DATE_NOT_EXTRACTED ->
                        "No se pudo identificar la fecha del análisis. Completala con la del documento.";
                case DATE_REVIEW_REQUIRED -> "Revisá que la fecha extraída coincida con el documento.";
            };
        }
    }
}
