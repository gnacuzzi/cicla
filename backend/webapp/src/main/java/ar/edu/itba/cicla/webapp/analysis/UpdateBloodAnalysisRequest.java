package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import java.time.LocalDate;
import java.util.List;
import java.util.stream.IntStream;

public record UpdateBloodAnalysisRequest(LocalDate analysisDate, List<ResultRequest> results) {
    public List<PendingAnalysisResultUpdate> toUpdates() {
        if (results == null) throw new IllegalArgumentException("results are required");
        return IntStream.range(0, results.size())
                .mapToObj(position -> {
                    ResultRequest result = results.get(position);
                    if (result == null) throw new IllegalArgumentException("results must not contain null values");
                    return result.toUpdate(position);
                })
                .toList();
    }

    public List<NewAnalysisResult> toResults() {
        if (results == null) throw new IllegalArgumentException("results are required");
        return IntStream.range(0, results.size())
                .mapToObj(position -> {
                    ResultRequest result = results.get(position);
                    if (result == null) throw new IllegalArgumentException("results must not contain null values");
                    return result.toModel(position);
                })
                .toList();
    }

    public record ResultRequest(Long id, String originalName, String value, AnalysisValueType valueType,
                                String unit, ReferenceRangeRequest referenceRange,
                                ResultClassification classification) {
        private NewAnalysisResult toModel(int position) {
            AnalysisValueType resolvedValueType = valueType == null ? AnalysisValueType.UNKNOWN : valueType;
            ResultClassification resolvedClassification = classification == null
                    ? ResultClassification.UNCLASSIFIED
                    : classification;
            ReferenceRange range = referenceRange == null ? null : referenceRange.toModel();
            return new NewAnalysisResult(position, originalName, value, resolvedValueType, unit, range,
                    resolvedClassification);
        }

        private PendingAnalysisResultUpdate toUpdate(int position) {
            ResultClassification resolvedClassification = classification == null
                    ? ResultClassification.UNCLASSIFIED
                    : classification;
            ReferenceRange range = referenceRange == null ? null : referenceRange.toModel();
            return new PendingAnalysisResultUpdate(id, position, originalName, value, valueType, unit, range,
                    resolvedClassification);
        }
    }

    public record ReferenceRangeRequest(String minimum, String maximum, String originalText) {
        private ReferenceRange toModel() {
            return new ReferenceRange(minimum, maximum, originalText);
        }
    }
}
