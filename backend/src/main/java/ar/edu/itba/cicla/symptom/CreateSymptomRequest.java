package ar.edu.itba.cicla.symptom;

import java.time.LocalDate;

public record CreateSymptomRequest(LocalDate date, String symptom) {
}
