package ar.edu.itba.cicla.model.contraception;

import java.util.Map;

public class ContraceptiveValidationException extends IllegalArgumentException {
    private final Map<String, String> fieldErrors;

    public ContraceptiveValidationException(Map<String, String> fieldErrors) {
        super("Revisá los datos del método anticonceptivo.");
        this.fieldErrors = Map.copyOf(fieldErrors);
    }

    public Map<String, String> fieldErrors() {
        return fieldErrors;
    }
}
