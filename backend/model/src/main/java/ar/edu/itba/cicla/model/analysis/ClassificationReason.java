package ar.edu.itba.cicla.model.analysis;

/** Motivo estable por el que el backend asigno la clasificacion de un resultado. */
public enum ClassificationReason {
    VALUE_BELOW_MINIMUM,
    VALUE_WITHIN_RANGE,
    VALUE_ABOVE_MAXIMUM,
    AMBIGUOUS_REFERENCE_RANGE,
    MISSING_REFERENCE_RANGE,
    NON_NUMERIC_VALUE,
    BOUNDED_VALUE,
    UNPARSABLE_VALUE,
    UNPARSABLE_REFERENCE_RANGE;

    /**
     * Compatibilidad temporal para los constructores previos a SCRUM-62.
     * El service reemplaza este valor por el motivo especifico al clasificar.
     */
    public static ClassificationReason legacyDefault(ResultClassification classification) {
        return switch (classification) {
            case BELOW_RANGE -> VALUE_BELOW_MINIMUM;
            case WITHIN_RANGE -> VALUE_WITHIN_RANGE;
            case ABOVE_RANGE -> VALUE_ABOVE_MAXIMUM;
            case UNCLASSIFIED -> UNPARSABLE_VALUE;
        };
    }

    public boolean isConsistentWith(ResultClassification classification) {
        return switch (classification) {
            case BELOW_RANGE -> this == VALUE_BELOW_MINIMUM;
            case WITHIN_RANGE -> this == VALUE_WITHIN_RANGE;
            case ABOVE_RANGE -> this == VALUE_ABOVE_MAXIMUM;
            case UNCLASSIFIED -> this != VALUE_BELOW_MINIMUM
                    && this != VALUE_WITHIN_RANGE
                    && this != VALUE_ABOVE_MAXIMUM;
        };
    }
}
