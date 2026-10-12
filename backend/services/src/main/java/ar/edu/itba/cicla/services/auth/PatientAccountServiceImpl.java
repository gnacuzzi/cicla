package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.interfaces.auth.PatientAccountService;
import java.time.Clock;
import java.time.LocalDate;
import java.time.Period;
import java.util.Optional;
import org.springframework.stereotype.Service;

@Service
public class PatientAccountServiceImpl implements PatientAccountService {
    private final PatientAccountDao repository;
    private final Clock clock;

    public PatientAccountServiceImpl(PatientAccountDao repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }

    @Override
    public Optional<Integer> findAgeByPatientId(long patientId) {
        if (patientId <= 0) throw new IllegalArgumentException("Patient id must be positive");
        LocalDate today = LocalDate.now(clock);
        return repository.findBirthDateByPatientId(patientId).map(birthDate -> {
            if (birthDate.isAfter(today)) {
                throw new IllegalStateException("Recorded birth date is in the future");
            }
            return Period.between(birthDate, today).getYears();
        });
    }
}
