package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.interfaces.auth.PatientAccountService;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.UpdatePatientData;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.time.Clock;
import java.time.LocalDate;
import java.time.Period;
import java.util.Optional;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class PatientAccountServiceImpl implements PatientAccountService {
    private final PatientAccountDao repository;
    private final Clock clock;

    public PatientAccountServiceImpl(PatientAccountDao repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }

    @Override
    @Transactional
    public PatientAccount updateProfile(long patientId, UpdatePatientData request) {
        if (patientId <= 0) throw new IllegalArgumentException("Patient id must be positive");
        String firstName = request.firstName() == null ? "" : request.firstName().strip();
        String lastName = request.lastName() == null ? "" : request.lastName().strip();
        Map<String, String> errors = new LinkedHashMap<>();
        if (firstName.isEmpty()) errors.put("firstName", "Debés completar el nombre.");
        else if (firstName.length() > ValidationLimits.PERSON_NAME_MAX_LENGTH)
            errors.put("firstName", "El nombre no puede superar los 100 caracteres.");
        if (lastName.isEmpty()) errors.put("lastName", "Debés completar el apellido.");
        else if (lastName.length() > ValidationLimits.PERSON_NAME_MAX_LENGTH)
            errors.put("lastName", "El apellido no puede superar los 100 caracteres.");
        if (request.birthDate() == null) errors.put("birthDate", "Debés completar la fecha de nacimiento.");
        else if (request.birthDate().getYear() < 1) errors.put("birthDate", "Ingresá una fecha válida.");
        else if (request.birthDate().isAfter(LocalDate.now(clock)))
            errors.put("birthDate", "La fecha de nacimiento no puede ser posterior a hoy.");
        if (!errors.isEmpty()) throw new RegistrationException("VALIDATION_ERROR", "Revisá los datos del formulario.", errors);
        return repository.updateProfile(patientId, firstName, lastName, request.birthDate())
                .orElseThrow(() -> new RegistrationException("PATIENT_NOT_FOUND", "No encontramos tu perfil.", Map.of()));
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
