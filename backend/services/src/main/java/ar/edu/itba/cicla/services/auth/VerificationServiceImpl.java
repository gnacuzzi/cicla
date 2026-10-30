package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.VerificationDao;
import ar.edu.itba.cicla.interfaces.auth.VerificationService;
import ar.edu.itba.cicla.interfaces.mail.VerificationMailer;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.model.auth.VerificationResult;
import ar.edu.itba.cicla.model.auth.VerificationToken;
import ar.edu.itba.cicla.model.auth.VerificationEmail;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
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
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class VerificationServiceImpl implements VerificationService {
    private static final long TOKEN_LIFETIME_SECONDS = 86400;
    private final VerificationDao repository;
    private final Optional<VerificationMailer> mailer;
    private final Clock clock;
    private final String baseUrl;
    private final SecureRandom random = new SecureRandom();
    private final TransactionTemplate transactions;

    public VerificationServiceImpl(VerificationDao repository, Optional<VerificationMailer> mailer, Clock clock,
            @Value("${cicla.mail.verification-base-url:http://127.0.0.1:8080}") String baseUrl,
            PlatformTransactionManager transactionManager) {
        URI uri = URI.create(baseUrl);
        boolean local = "http".equals(uri.getScheme()) && uri.getHost() != null
                && java.util.Set.of("localhost", "127.0.0.1", "[::1]").contains(uri.getHost());
        if (uri.getHost() == null || (!"https".equals(uri.getScheme()) && !local)
                || uri.getRawUserInfo() != null || uri.getRawQuery() != null || uri.getRawFragment() != null
                || (uri.getPath() != null && !uri.getPath().isEmpty() && !uri.getPath().equals("/")))
            throw new IllegalArgumentException("Verification base URL must be an HTTPS origin or local HTTP origin");
        this.repository = repository;
        this.mailer = mailer;
        this.clock = clock;
        this.baseUrl = baseUrl.replaceAll("/$", "");
        this.transactions = new TransactionTemplate(transactionManager);
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public Optional<VerificationEmail> prepareInitial(long id, String firstName, String email) {
        if (mailer.isEmpty()) return Optional.empty();
        return Optional.of(prepare(id, firstName, email));
    }

    @Override
    @Transactional(propagation = Propagation.NEVER)
    public boolean sendInitial(VerificationEmail email) {
        if (mailer.isEmpty()) return false;
        try {
            mailer.get().send(email.email(), email.firstName(), email.link());
            return true;
        } catch (RuntimeException exception) {
            // El alta ya fue confirmada. No propagar detalles SMTP ni pedir otro registro.
            return false;
        }
    }

    @Override
    @Transactional(propagation = Propagation.NEVER)
    public void resend(String email) {
        if (mailer.isEmpty()) throw new RegistrationException("MAIL_NOT_CONFIGURED",
                "El envío de correos todavía no está disponible. Intentá más tarde.", Map.of());
        if (email == null || email.length() > ValidationLimits.EMAIL_MAX_LENGTH) return;
        String normalized = email.strip().toLowerCase(Locale.ROOT);
        var prepared = transactions.execute(status -> {
            var account = repository.lockPendingAccount(normalized);
            if (account == null || account.verified()) return null;
            if (account.sentAt() != null
                    && account.sentAt().toInstant().plusSeconds(60).isAfter(clock.instant())) return null;
            return prepare(account.id(), account.firstName(), normalized);
        });
        // execute ya confirmó y liberó el lock. La respuesta no revela cuenta ni entrega SMTP.
        // No se depende de la anotación de sendInitial en esta autoinvocación.
        if (prepared != null) sendInitial(prepared);
    }

    private VerificationEmail prepare(long id, String firstName, String email) {
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        var now = clock.instant();
        repository.save(id, digest(token), now, now.plusSeconds(TOKEN_LIFETIME_SECONDS));
        return new VerificationEmail(email, firstName, baseUrl + "/verify-email?token=" + token);
    }

    public VerificationResult inspect(String token) { return result(find(token, false)); }

    @Transactional
    public VerificationResult verify(String token) {
        var saved = find(token, true);
        var result = result(saved);
        if (result != VerificationResult.PENDING) return result;
        repository.consume(saved.patientId(), clock.instant());
        return VerificationResult.VERIFIED;
    }

    private VerificationToken find(String token, boolean lock) {
        if (token == null || !token.matches("[A-Za-z0-9_-]{43}")) return null;
        return repository.find(digest(token), lock);
    }

    private VerificationResult result(VerificationToken token) {
        if (token == null) return VerificationResult.INVALID;
        if (token.used()) return VerificationResult.USED;
        if (!token.expiresAt().isAfter(clock.instant())) return VerificationResult.EXPIRED;
        return VerificationResult.PENDING;
    }

    public static String digest(String token) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException exception) { throw new IllegalStateException("SHA-256 unavailable"); }
    }

}
