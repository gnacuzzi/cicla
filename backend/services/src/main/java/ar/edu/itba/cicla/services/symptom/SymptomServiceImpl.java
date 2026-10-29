package ar.edu.itba.cicla.services.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import ar.edu.itba.cicla.model.symptom.SymptomText;
import ar.edu.itba.cicla.model.symptom.DuplicateSymptomException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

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
    @Transactional
    public SymptomRecord create(long patientId, LocalDate date, String symptom) {
        if (date == null) throw new IllegalArgumentException("A date is required");
        var normalized = normalizeSymptom(symptom);
        repository.lockPatient(patientId);
        rejectDuplicate(patientId, date, normalized, null);
        return repository.create(patientId, date, normalized);
    }

    @Override
    @Transactional
    public Optional<SymptomRecord> update(long patientId, long id, String symptom) {
        var normalized = normalizeSymptom(symptom);
        repository.lockPatient(patientId);
        var saved = repository.findById(patientId, id);
        if (saved.isEmpty()) return Optional.empty();
        rejectDuplicate(patientId, saved.get().date(), normalized, id);
        return repository.update(patientId, id, normalized);
    }

    @Override
    public boolean delete(long patientId, long id) {
        return repository.delete(patientId, id);
    }

    private static String normalizeSymptom(String symptom) {
        if (symptom == null || symptom.isBlank()
                || symptom.strip().length() > ValidationLimits.SYMPTOM_MAX_LENGTH) {
            throw new IllegalArgumentException("A symptom of 1 to 100 characters is required");
        }
        return SymptomText.normalize(symptom);
    }

    private void rejectDuplicate(long patientId, LocalDate date, String symptom, Long excludedId) {
        boolean exists = repository.findByPatientId(patientId, date).stream()
                .filter(record -> excludedId == null || record.id() != excludedId)
                .anyMatch(record -> SymptomText.key(record.symptom()).equals(SymptomText.key(symptom)));
        if (exists) throw new DuplicateSymptomException();
    }
}
