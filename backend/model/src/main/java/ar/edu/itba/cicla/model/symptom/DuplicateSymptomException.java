package ar.edu.itba.cicla.model.symptom;

public class DuplicateSymptomException extends RuntimeException {
    public DuplicateSymptomException() {
        super("This symptom is already registered for that day");
    }
}
