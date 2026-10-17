package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

public record NewAnalysisResult(int position, String originalName, String value,
                                AnalysisValueType valueType, String unit,
                                ReferenceRange referenceRange,
                                ResultClassification classification,
                                ClassificationReason classificationReason) {
    public NewAnalysisResult {
        if (position < 0) throw new IllegalArgumentException("position must not be negative");
        Objects.requireNonNull(valueType, "valueType");
        Objects.requireNonNull(classification, "classification");
        Objects.requireNonNull(classificationReason, "classificationReason");
        if (!classificationReason.isConsistentWith(classification)) {
            throw new IllegalArgumentException("classification reason is inconsistent with classification");
        }
    }

    public NewAnalysisResult(int position, String originalName, String value,
                             AnalysisValueType valueType, String unit,
                             ReferenceRange referenceRange, ResultClassification classification) {
        this(position, originalName, value, valueType, unit, referenceRange, classification,
                ClassificationReason.legacyDefault(classification));
    }
}
