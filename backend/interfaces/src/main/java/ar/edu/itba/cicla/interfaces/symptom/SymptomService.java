package ar.edu.itba.cicla.interfaces.symptom;

import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;
public interface SymptomService {
    List<SymptomRecord> list(long patientId, LocalDate date);
    SymptomRecord create(long patientId, LocalDate date, String symptom);
}
