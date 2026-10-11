package ar.edu.itba.cicla.model.symptom;

import java.time.LocalDate;
public record SymptomRecord(long id, long patientId, LocalDate date, String symptom) {}
