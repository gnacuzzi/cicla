package ar.edu.itba.cicla.services.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;

@Service
public class SymptomServiceImpl implements SymptomService {
    private final SymptomDao repository;

    public SymptomServiceImpl(SymptomDao repository) {
        this.repository = repository;
    }

    @Override
    public List<SymptomRecord> list(long patientId, LocalDate date) {
        return repository.findByPatientId(patientId, date);
    }

    @Override
    public SymptomRecord create(long patientId, LocalDate date, String symptom) {
        if (date == null) throw new IllegalArgumentException("A date is required");
        return repository.create(patientId, date, normalizeSymptom(symptom));
    }

    @Override
    public Optional<SymptomRecord> update(long patientId, long id, String symptom) {
        return repository.update(patientId, id, normalizeSymptom(symptom));
    }

    @Override
    public boolean delete(long patientId, long id) {
        return repository.delete(patientId, id);
    }

    private static String normalizeSymptom(String symptom) {
        if (symptom == null || symptom.isBlank() || symptom.strip().length() > 100) {
            throw new IllegalArgumentException("A symptom of 1 to 100 characters is required");
        }
        return symptom.strip();
    }
}
