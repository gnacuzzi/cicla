package ar.edu.itba.cicla.model.cycle;

import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;

public record CycleSymptoms(LocalDate startDate, LocalDate endDate, LocalDate throughDate,
                            List<SymptomRecord> symptoms, List<SymptomFrequency> frequencies) {}
