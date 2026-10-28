package ar.edu.itba.cicla.interfaces.period;

import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.period.PeriodRange;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
public interface PeriodService {
    List<MenstrualPeriod> list(long patientId);
    List<MenstrualPeriod> replaceAll(long patientId, List<PeriodRange> periods);
    MenstrualPeriod create(long patientId, LocalDate startDate);
    Optional<MenstrualPeriod> updateEnd(long patientId, long id, LocalDate endDate);
    Optional<MenstrualPeriod> update(long patientId, long id, LocalDate startDate, LocalDate endDate);
    boolean delete(long patientId, long id);
}
