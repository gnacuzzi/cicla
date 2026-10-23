package ar.edu.itba.cicla.interfaces.symptom;

import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
public interface SymptomDao {
    void lockPatient(long patientId);
    Optional<SymptomRecord> findById(long patientId, long id);
    List<SymptomRecord> findByPatientId(long patientId, LocalDate date);
    List<SymptomRecord> findInRange(long patientId, LocalDate startDate, LocalDate endDate);
    SymptomRecord create(long patientId, LocalDate date, String symptom);
    Optional<SymptomRecord> update(long patientId, long id, String symptom);
    boolean delete(long patientId, long id);
}
