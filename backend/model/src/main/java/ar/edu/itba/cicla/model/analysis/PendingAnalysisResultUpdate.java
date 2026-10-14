package ar.edu.itba.cicla.model.analysis;

/** Fila enviada por la paciente al corregir un análisis pendiente. */
public record PendingAnalysisResultUpdate(Long id, int position, String originalName, String value,
                                          AnalysisValueType valueType, String unit,
                                          ReferenceRange referenceRange,
                                          ResultClassification classification) {
    public PendingAnalysisResultUpdate {
        if (id != null && id <= 0) throw new IllegalArgumentException("id must be positive");
        if (position < 0) throw new IllegalArgumentException("position must not be negative");
        if (classification == null) classification = ResultClassification.UNCLASSIFIED;
    }
}
