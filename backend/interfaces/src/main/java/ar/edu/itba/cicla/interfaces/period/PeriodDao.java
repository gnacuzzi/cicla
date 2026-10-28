package ar.edu.itba.cicla.interfaces.period;

import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
public interface PeriodDao {
    void lockPatient(long patientId);
    List<MenstrualPeriod> findByPatientId(long patientId);
    Optional<MenstrualPeriod> findById(long patientId, long id);
    MenstrualPeriod create(long patientId, LocalDate startDate, int durationDays);
    Optional<MenstrualPeriod> updateDuration(long patientId, long id, int durationDays);
    Optional<MenstrualPeriod> updateDates(long patientId, long id, LocalDate startDate, int durationDays);
    boolean delete(long patientId, long id);
    void deleteUncoveredSymptoms(long patientId, LocalDate startDate, LocalDate endDate);
}
