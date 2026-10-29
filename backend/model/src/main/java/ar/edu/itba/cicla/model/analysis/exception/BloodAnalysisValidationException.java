package ar.edu.itba.cicla.model.analysis.exception;

import java.util.Map;

public class BloodAnalysisValidationException extends IllegalArgumentException {
    private final Map<String, String> fieldErrors;

    public BloodAnalysisValidationException(String message, Map<String, String> fieldErrors) {
        super(message);
        this.fieldErrors = Map.copyOf(fieldErrors);
    }

    public Map<String, String> fieldErrors() {
        return fieldErrors;
    }
}
