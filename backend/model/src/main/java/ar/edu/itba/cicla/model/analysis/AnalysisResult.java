package ar.edu.itba.cicla.model.analysis;

public record AnalysisResult(long id, long analysisId, int position, String originalName,
                             String value, AnalysisValueType valueType, String unit,
                             ReferenceRange referenceRange,
                             ResultClassification classification) {}

