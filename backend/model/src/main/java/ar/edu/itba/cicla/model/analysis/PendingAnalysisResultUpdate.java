package ar.edu.itba.cicla.model.analysis;

/** Fila enviada por la paciente al corregir los datos estructurados de un análisis. */
public record PendingAnalysisResultUpdate(Long id, int position, String originalName, String value,
                                          AnalysisValueType valueType, String unit,
                                          ReferenceRange referenceRange,
                                          ResultClassification classification,
                                          ClassificationReason classificationReason) {
    public PendingAnalysisResultUpdate {
        if (id != null && id <= 0) throw new IllegalArgumentException("id must be positive");
        if (position < 0) throw new IllegalArgumentException("position must not be negative");
        if (classification == null) classification = ResultClassification.UNCLASSIFIED;
        if (classificationReason == null) {
            classificationReason = ClassificationReason.legacyDefault(classification);
        }
        if (!classificationReason.isConsistentWith(classification)) {
            throw new IllegalArgumentException("classification reason is inconsistent with classification");
        }
    }

    public PendingAnalysisResultUpdate(Long id, int position, String originalName, String value,
                                       AnalysisValueType valueType, String unit,
                                       ReferenceRange referenceRange, ResultClassification classification) {
        this(id, position, originalName, value, valueType, unit, referenceRange, classification,
                ClassificationReason.legacyDefault(classification == null
                        ? ResultClassification.UNCLASSIFIED : classification));
    }
}
