package ar.edu.itba.cicla.symptom;

public record SymptomResponse(long id, long patientId, String date, String symptom) {
}
