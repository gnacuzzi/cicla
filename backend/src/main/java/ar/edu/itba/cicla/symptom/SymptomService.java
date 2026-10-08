package ar.edu.itba.cicla.symptom;

import java.time.LocalDate;
import java.util.List;
import org.springframework.stereotype.Service;

@Service
public class SymptomService {
    private static final long DEMO_PATIENT_ID = 1L;
    private final SymptomRepository repository;

    public SymptomService(SymptomRepository repository) {
        this.repository = repository;
    }

    public List<SymptomResponse> list(LocalDate date) {
        return repository.findByPatientId(DEMO_PATIENT_ID, date);
    }

    public SymptomResponse create(LocalDate date, String symptom) {
        if (date == null || symptom == null || symptom.isBlank() || symptom.strip().length() > 100) {
            throw new IllegalArgumentException("A date and a symptom of 1 to 100 characters are required");
        }
        return repository.create(DEMO_PATIENT_ID, date, symptom.strip());
    }
}
