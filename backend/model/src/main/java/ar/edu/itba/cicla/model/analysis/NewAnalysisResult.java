package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

public record NewAnalysisResult(int position, String originalName, String value,
                                AnalysisValueType valueType, String unit,
                                ReferenceRange referenceRange,
                                ResultClassification classification) {
    public NewAnalysisResult {
        if (position < 0) throw new IllegalArgumentException("position must not be negative");
        Objects.requireNonNull(valueType, "valueType");
        Objects.requireNonNull(classification, "classification");
    }
}

