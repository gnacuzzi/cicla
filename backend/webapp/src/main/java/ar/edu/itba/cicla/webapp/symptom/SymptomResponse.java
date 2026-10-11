package ar.edu.itba.cicla.webapp.symptom;

import ar.edu.itba.cicla.model.symptom.SymptomRecord;
public record SymptomResponse(long id, long patientId, String date, String symptom) {
    public static SymptomResponse from(SymptomRecord symptom) {
        return new SymptomResponse(symptom.id(), symptom.patientId(), symptom.date().toString(), symptom.symptom());
    }
}
