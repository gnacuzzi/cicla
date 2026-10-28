package ar.edu.itba.cicla.interfaces.cycle;

import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import ar.edu.itba.cicla.model.cycle.CycleSymptoms;
import ar.edu.itba.cicla.model.cycle.CycleSummary;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface CycleService {
    List<MenstrualCycle> recentCompleted(long patientId);
    CycleSummary summary(long patientId);
    Optional<CycleSymptoms> symptoms(long patientId, LocalDate startDate);
}
