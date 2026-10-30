package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.SessionDao;
import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.model.auth.AccountCredentials;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.model.auth.LoginResult;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class LoginServiceImpl implements LoginService {
    private static final Pattern EMAIL = Pattern.compile(
        "^[A-Za-z0-9_%+\\-]+(?:\\.[A-Za-z0-9_%+\\-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9\\-]*[A-Za-z0-9])?\\.)+[A-Za-z]{2,63}$");
    private static final Pattern TOKEN = Pattern.compile("[A-Za-z0-9_-]{43}");
    private final SessionDao repository;
    private final PasswordHasher encoder;
    private final Clock clock;
    private final Duration duration;
    private final SecureRandom random = new SecureRandom();
    private final String dummyHash;

    public LoginServiceImpl(SessionDao repository, PasswordHasher encoder, Clock clock,
            @Value("${cicla.session.duration:P30D}") Duration duration) {
        if (duration.isNegative() || duration.isZero()) throw new IllegalArgumentException("Session duration must be positive");
        this.repository = repository;
        this.encoder = encoder;
        this.clock = clock;
        this.duration = duration;
        this.dummyHash = encoder.encode(Base64.getEncoder().encodeToString(random.generateSeed(32)));
    }

    @Transactional
    public LoginResult login(LoginCredentials request) {
        String email = request.email() == null ? "" : request.email().strip().toLowerCase(Locale.ROOT);
        String password = request.password();
        Map<String, String> errors = new LinkedHashMap<>();
        if (email.isEmpty()) errors.put("email", "Debés completar el email.");
        else if (email.length() > ValidationLimits.EMAIL_MAX_LENGTH) errors.put("email", "El email es demasiado largo.");
        else if (!EMAIL.matcher(email).matches()) errors.put("email", "Ingresá un email válido.");
        if (password == null || password.isBlank()) errors.put("password", "Debés completar la contraseña.");
        else if (password.length() > ValidationLimits.PASSWORD_MAX_LENGTH)
            errors.put("password", "La contraseña no puede superar los 128 caracteres.");
        if (!errors.isEmpty()) throw new RegistrationException("VALIDATION_ERROR", "Revisá los datos del formulario.", errors);
        var account = repository.findAccount(email);
        boolean matches = encoder.matches(password, account.map(AccountCredentials::hash).orElse(dummyHash));
        if (!matches || account.isEmpty()) throw invalidCredentials();
        var saved = account.orElseThrow();
        if (!"VERIFIED".equals(saved.patient().status())) throw new RegistrationException("EMAIL_NOT_VERIFIED",
                "Verificá tu email para iniciar sesión.", Map.of());
        byte[] bytes = new byte[32]; random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        Instant now = clock.instant(), expiresAt = now.plus(duration);
        if (!repository.createIfCredentialsMatch(hash(token), saved.patient().id(), saved.hash(),
                now, expiresAt)) throw invalidCredentials();
        if (encoder.upgradeEncoding(saved.hash()))
            repository.upgradeHash(saved.patient().id(), saved.hash(), encoder.encode(password));
        return new LoginResult(token, "Bearer", expiresAt, saved.patient());
    }

    public Optional<PatientIdentity> authenticate(String token) {
        if (token == null || !TOKEN.matcher(token).matches()) return Optional.empty();
        return repository.findSession(hash(token), clock.instant());
    }

    @Transactional
    public void logout(String token) {
        repository.revoke(hash(token));
    }

    public static String hash(String token) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException impossible) { throw new IllegalStateException(impossible); }
    }

    private static RegistrationException invalidCredentials() {
        return new RegistrationException("INVALID_CREDENTIALS",
                "El email o la contraseña son incorrectos.", Map.of());
    }

}
