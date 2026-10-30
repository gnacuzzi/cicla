package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.PositiveOrZero;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;
import java.util.List;
import java.util.stream.IntStream;

public record UpdateBloodAnalysisRequest(
        @NotNull(message = "La versión del análisis es obligatoria.")
        @PositiveOrZero(message = "La versión del análisis no puede ser negativa.")
        Long version,
        LocalDate analysisDate,
        @NotNull(message = "Los resultados son obligatorios.")
        List<@NotNull(message = "El resultado es obligatorio.") @Valid ResultRequest> results) {
    public List<PendingAnalysisResultUpdate> toUpdates() {
        return IntStream.range(0, results.size())
                .mapToObj(position -> results.get(position).toUpdate(position))
                .toList();
    }

    public List<NewAnalysisResult> toResults() {
        return IntStream.range(0, results.size())
                .mapToObj(position -> results.get(position).toModel(position))
                .toList();
    }

    public record ResultRequest(@Positive(message = "El id del resultado debe ser positivo.") Long id,
                                @Size(max = ValidationLimits.ANALYSIS_RESULT_NAME_MAX_LENGTH,
                                        message = "El nombre del resultado no puede superar los 255 caracteres.")
                                String originalName,
                                @Size(max = ValidationLimits.ANALYSIS_RESULT_VALUE_MAX_LENGTH,
                                        message = "El valor no puede superar los 255 caracteres.")
                                String value,
                                AnalysisValueType valueType,
                                @Size(max = ValidationLimits.ANALYSIS_UNIT_MAX_LENGTH,
                                        message = "La unidad no puede superar los 100 caracteres.")
                                String unit,
                                @Valid ReferenceRangeRequest referenceRange,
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

    public record ReferenceRangeRequest(
            @Size(max = ValidationLimits.ANALYSIS_RANGE_BOUND_MAX_LENGTH,
                    message = "El mínimo de referencia no puede superar los 100 caracteres.")
            String minimum,
            @Size(max = ValidationLimits.ANALYSIS_RANGE_BOUND_MAX_LENGTH,
                    message = "El máximo de referencia no puede superar los 100 caracteres.")
            String maximum,
            @Size(max = ValidationLimits.ANALYSIS_RANGE_TEXT_MAX_LENGTH,
                    message = "El rango de referencia no puede superar los 500 caracteres.")
            String originalText,
            Boolean minimumInclusive,
            Boolean maximumInclusive) {
        public ReferenceRangeRequest(String minimum, String maximum, String originalText) {
            this(minimum, maximum, originalText,
                    minimum == null ? null : true, maximum == null ? null : true);
        }

        private ReferenceRange toModel() {
            return new ReferenceRange(minimum, maximum, originalText, minimumInclusive, maximumInclusive);
        }
    }
}
