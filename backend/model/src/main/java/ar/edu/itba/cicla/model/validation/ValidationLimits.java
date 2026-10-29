package ar.edu.itba.cicla.model.validation;

/** Límites que forman parte del contrato de entrada y de las reglas del dominio. */
public final class ValidationLimits {
    public static final int PERSON_NAME_MAX_LENGTH = 100;
    public static final int EMAIL_MAX_LENGTH = 254;
    public static final int PASSWORD_MIN_LENGTH = 8;
    public static final int PASSWORD_MAX_LENGTH = 128;
    public static final int CONTRACEPTIVE_METHOD_NAME_MAX_LENGTH = 100;
    public static final int SYMPTOM_MAX_LENGTH = 100;
    public static final int STUDY_NAME_MAX_LENGTH = 255;
    public static final int DOCUMENT_FILE_NAME_MAX_LENGTH = 255;
    public static final int ANALYSIS_RESULT_NAME_MAX_LENGTH = 255;
    public static final int ANALYSIS_RESULT_VALUE_MAX_LENGTH = 255;
    public static final int ANALYSIS_UNIT_MAX_LENGTH = 100;
    public static final int ANALYSIS_RANGE_BOUND_MAX_LENGTH = 100;
    public static final int ANALYSIS_RANGE_TEXT_MAX_LENGTH = 500;
    public static final int ANALYSIS_DOCUMENT_MAX_BYTES = 10 * 1024 * 1024;

    private ValidationLimits() {}
}
