package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.auth.VerificationService;
import ar.edu.itba.cicla.model.auth.DuplicateEmailException;
import ar.edu.itba.cicla.model.auth.RegisteredPatient;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.time.Clock;
import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class RegistrationServiceImpl implements RegistrationService {
    private static final Pattern EMAIL = Pattern.compile(
            "^[A-Za-z0-9_%+\\-]+(?:\\.[A-Za-z0-9_%+\\-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9\\-]*[A-Za-z0-9])?\\.)+[A-Za-z]{2,63}$");
    private final PatientAccountDao repository;
    private final PasswordHasher encoder;
    private final Clock clock;
    private final VerificationService verification;

    public RegistrationServiceImpl(PatientAccountDao repository, PasswordHasher encoder, Clock clock,
                               VerificationService verification) {
        this.repository = repository;
        this.encoder = encoder;
        this.clock = clock;
        this.verification = verification;
    }

    @Transactional
    public RegisteredPatient register(RegistrationData request) {
        String firstName = clean(request.firstName());
        String lastName = clean(request.lastName());
        String email = clean(request.email()).toLowerCase(Locale.ROOT);
        Map<String, String> errors = new LinkedHashMap<>();
        if (firstName.isEmpty()) {
            errors.put("firstName", "Debés completar el nombre.");
        } else if (firstName.length() > ValidationLimits.PERSON_NAME_MAX_LENGTH) {
            errors.put("firstName", "El nombre no puede superar los 100 caracteres.");
        }
        if (lastName.isEmpty()) {
            errors.put("lastName", "Debés completar el apellido.");
        } else if (lastName.length() > ValidationLimits.PERSON_NAME_MAX_LENGTH) {
            errors.put("lastName", "El apellido no puede superar los 100 caracteres.");
        }
        if (email.isEmpty()) {
            errors.put("email", "Debés completar el email.");
        } else if (email.length() > ValidationLimits.EMAIL_MAX_LENGTH) {
            errors.put("email", "El email es demasiado largo.");
        } else if (!EMAIL.matcher(email).matches()) {
            errors.put("email", "Ingresá un email válido.");
        }
        if (request.birthDate() == null) {
            errors.put("birthDate", "Debés completar la fecha de nacimiento.");
        } else if (request.birthDate().getYear() < 1) {
            errors.put("birthDate", "Ingresá una fecha válida.");
        } else if (request.birthDate().isAfter(LocalDate.now(clock))) {
            errors.put("birthDate", "La fecha de nacimiento no puede ser posterior a hoy.");
        }
        String password = request.password();
        if (password == null || password.isBlank()) {
            errors.put("password", "Debés completar la contraseña.");
        } else if (password.length() < ValidationLimits.PASSWORD_MIN_LENGTH) {
            errors.put("password", "La contraseña debe tener al menos 8 caracteres.");
        } else if (password.length() > ValidationLimits.PASSWORD_MAX_LENGTH) {
            errors.put("password", "La contraseña no puede superar los 128 caracteres.");
        } else if (CommonPasswords.contains(password)) {
            errors.put("password", "Esa contraseña es muy común. Elegí otra más difícil de adivinar.");
        }
        if (!errors.isEmpty())
            throw new RegistrationException("VALIDATION_ERROR", "Revisá los datos del formulario.", errors);

        String hash = encoder.encode(password);
        long id;
        try {
            id = repository.create(firstName, lastName, request.birthDate(), email, hash);
        } catch (DuplicateEmailException exception) {
            throw new RegistrationException("EMAIL_ALREADY_EXISTS", "Ese email ya está registrado.",
                    Map.of("email", "Ese email ya está registrado."));
        }
        boolean emailSent = verification.sendInitial(id, firstName, email);
        return new RegisteredPatient(id, firstName, lastName, email, request.birthDate(),
                "PENDING_VERIFICATION", emailSent);
    }

    private String clean(String value) { return value == null ? "" : value.strip(); }
}
