package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetDao;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetService;
import ar.edu.itba.cicla.interfaces.mail.PasswordResetMailer;
import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import ar.edu.itba.cicla.model.auth.PasswordResetToken;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class PasswordResetServiceImpl implements PasswordResetService {
    private static final long TOKEN_LIFETIME_SECONDS = 1800;
    private static final long COOLDOWN_SECONDS = 60;
    private static final Pattern TOKEN = Pattern.compile("[A-Za-z0-9_-]{43}");
    private static final Pattern EMAIL = Pattern.compile(
            "^[A-Za-z0-9_%+\\-]+(?:\\.[A-Za-z0-9_%+\\-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9\\-]*[A-Za-z0-9])?\\.)+[A-Za-z]{2,63}$");
    private final PasswordResetDao repository;
    private final PasswordHasher encoder;
    private final Optional<PasswordResetMailer> mailer;
    private final Clock clock;
    private final String baseUrl;
    private final SecureRandom random = new SecureRandom();
    private final TransactionTemplate transactions;

    public PasswordResetServiceImpl(PasswordResetDao repository, PasswordHasher encoder,
            Optional<PasswordResetMailer> mailer, Clock clock,
            @Value("${cicla.mail.password-reset-base-url:${cicla.mail.verification-base-url:http://127.0.0.1:8080}}") String baseUrl,
            PlatformTransactionManager transactionManager) {
        URI uri = URI.create(baseUrl);
        boolean local = "http".equals(uri.getScheme()) && uri.getHost() != null
                && Set.of("localhost", "127.0.0.1", "[::1]").contains(uri.getHost());
        if (uri.getHost() == null || (!"https".equals(uri.getScheme()) && !local)
                || uri.getRawUserInfo() != null || uri.getRawQuery() != null || uri.getRawFragment() != null
                || (uri.getPath() != null && !uri.getPath().isEmpty() && !uri.getPath().equals("/")))
            throw new IllegalArgumentException("Password reset base URL must be an HTTPS origin or local HTTP origin");
        this.repository = repository;
        this.encoder = encoder;
        this.mailer = mailer;
        this.clock = clock;
        this.baseUrl = baseUrl.replaceAll("/$", "");
        this.transactions = new TransactionTemplate(transactionManager);
    }

    @Override
    @Transactional(propagation = Propagation.NEVER)
    public void request(String email) {
        String normalized = email == null ? "" : email.strip().toLowerCase(Locale.ROOT);
        String error = normalized.isEmpty() ? "Debés completar el email."
                : normalized.length() > ValidationLimits.EMAIL_MAX_LENGTH ? "El email es demasiado largo."
                : !EMAIL.matcher(normalized).matches() ? "Ingresá un email válido." : null;
        if (error != null) throw validation("email", error);
        if (mailer.isEmpty()) throw new RegistrationException("MAIL_NOT_CONFIGURED",
                "El envío de correos todavía no está disponible. Intentá más tarde.", Map.of());
        var prepared = transactions.execute(status -> {
            var account = repository.lockAccount(normalized);
            if (account.isEmpty()) return null;
            var saved = account.orElseThrow();
            var now = clock.instant();
            if (saved.sentAt() != null && saved.sentAt().plusSeconds(COOLDOWN_SECONDS).isAfter(now)) return null;
            byte[] bytes = new byte[32];
            random.nextBytes(bytes);
            String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
            repository.save(saved.patientId(), digest(token), now, now.plusSeconds(TOKEN_LIFETIME_SECONDS));
            return new ResetEmail(normalized, saved.firstName(), baseUrl + "/reset-password?token=" + token);
        });
        if (prepared == null) return;
        try {
            // El token/cooldown ya está confirmado; SMTP no retiene conexión ni lock de cuenta.
            mailer.orElseThrow().send(prepared.email(), prepared.firstName(), prepared.link());
        } catch (RuntimeException exception) {
            // La misma respuesta genérica que una cuenta inexistente. Reintento tras 60 s.
            // No restaurar tokens previos ni actualizar estado al finalizar un envío tardío.
        }
    }

    private record ResetEmail(String email, String firstName, String link) {
        @Override public String toString() { return "ResetEmail[redacted]"; }
    }

    @Override
    public PasswordResetResult inspect(String token) {
        return result(find(token));
    }

    @Override
    @Transactional
    public PasswordResetResult reset(String token, String password) {
        var state = result(find(token));
        if (state != PasswordResetResult.PENDING) return state;
        validatePassword(password);
        String passwordHash = encoder.encode(password);
        // Recheck validity in the atomic DAO operation after hashing and acquiring locks.
        if (repository.resetPassword(digest(token), passwordHash, clock.instant())) return PasswordResetResult.RESET;
        state = result(find(token));
        return state == PasswordResetResult.PENDING ? PasswordResetResult.INVALID : state;
    }

    private Optional<PasswordResetToken> find(String token) {
        if (token == null || !TOKEN.matcher(token).matches()) return Optional.empty();
        return repository.find(digest(token));
    }

    private PasswordResetResult result(Optional<PasswordResetToken> token) {
        if (token.isEmpty()) return PasswordResetResult.INVALID;
        var saved = token.orElseThrow();
        if (saved.used()) return PasswordResetResult.USED;
        if (!saved.expiresAt().isAfter(clock.instant())) return PasswordResetResult.EXPIRED;
        return PasswordResetResult.PENDING;
    }

    private void validatePassword(String password) {
        String error = password == null || password.isBlank() ? "Debés completar la contraseña."
                : password.length() < ValidationLimits.PASSWORD_MIN_LENGTH
                        ? "La contraseña debe tener al menos 8 caracteres."
                : password.length() > ValidationLimits.PASSWORD_MAX_LENGTH
                        ? "La contraseña no puede superar los 128 caracteres."
                : CommonPasswords.contains(password) ? "Esa contraseña es muy común. Elegí otra más difícil de adivinar." : null;
        if (error != null) throw validation("password", error);
    }

    private RegistrationException validation(String field, String error) {
        return new RegistrationException("VALIDATION_ERROR", "Revisá los datos del formulario.", Map.of(field, error));
    }

    private String digest(String token) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(token.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException("SHA-256 unavailable", exception);
        }
    }
}
