package ar.edu.itba.cicla.interfaces.symptom;

import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;
public interface SymptomDao {
    List<SymptomRecord> findByPatientId(long patientId, LocalDate date);
    SymptomRecord create(long patientId, LocalDate date, String symptom);
}
