package ar.edu.itba.cicla.model.history;

import java.time.LocalDate;

public record StudyPosition(LocalDate date, MedicalHistory.Study.Type type, long id) {}
