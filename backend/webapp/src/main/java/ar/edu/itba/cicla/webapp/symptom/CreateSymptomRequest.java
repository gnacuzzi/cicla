package ar.edu.itba.cicla.webapp.symptom;

import java.time.LocalDate;

public record CreateSymptomRequest(LocalDate date, String symptom) {
}
