package ar.edu.itba.cicla.services.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;
import org.springframework.stereotype.Service;

@Service
public class SymptomServiceImpl implements SymptomService {
    private final SymptomDao repository;

    public SymptomServiceImpl(SymptomDao repository) {
        this.repository = repository;
    }

    public List<SymptomRecord> list(long patientId, LocalDate date) {
        return repository.findByPatientId(patientId, date);
    }

    public SymptomRecord create(long patientId, LocalDate date, String symptom) {
        if (date == null || symptom == null || symptom.isBlank() || symptom.strip().length() > 100) {
            throw new IllegalArgumentException("A date and a symptom of 1 to 100 characters are required");
        }
        return repository.create(patientId, date, symptom.strip());
    }
}
