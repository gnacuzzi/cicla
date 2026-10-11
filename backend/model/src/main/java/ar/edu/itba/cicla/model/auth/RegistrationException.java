package ar.edu.itba.cicla.model.auth;


import java.util.Map;

public class RegistrationException extends RuntimeException {
    private final String code;
    private final Map<String, String> fieldErrors;

    public RegistrationException(String code, String message, Map<String, String> fieldErrors) {
        super(message);
        this.code = code;
        this.fieldErrors = Map.copyOf(fieldErrors);
    }

    public String code() { return code; }
    public Map<String, String> fieldErrors() { return fieldErrors; }
}
