package ar.edu.itba.cicla.interfaces.period;

import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
public interface PeriodDao {
    List<MenstrualPeriod> findByPatientId(long patientId);
    Optional<MenstrualPeriod> findById(long patientId, long id);
    MenstrualPeriod create(long patientId, LocalDate startDate, int durationDays);
    Optional<MenstrualPeriod> updateDuration(long patientId, long id, int durationDays);
}
