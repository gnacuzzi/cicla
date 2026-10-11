package ar.edu.itba.cicla.auth;

import ar.edu.itba.cicla.mail.VerificationMailer;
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

@Service
public class VerificationService {
    private final VerificationRepository repository;
    private final Optional<VerificationMailer> mailer;
    private final Clock clock;
    private final String baseUrl;
    private final SecureRandom random = new SecureRandom();

    public VerificationService(VerificationRepository repository, Optional<VerificationMailer> mailer, Clock clock,
            @Value("${cicla.mail.verification-base-url:http://127.0.0.1:8080}") String baseUrl) {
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
    }

    public boolean sendInitial(long id, String firstName, String email) {
        if (mailer.isEmpty()) return false; // Local development can register pending accounts without SMTP.
        send(id, firstName, email);
        return true;
    }

    @Transactional
    public void resend(String email) {
        if (mailer.isEmpty()) throw new RegistrationException("MAIL_NOT_CONFIGURED",
                "El envío de correos todavía no está disponible. Intentá más tarde.", Map.of());
        if (email == null || email.length() > 254) return;
        email = email.strip().toLowerCase(Locale.ROOT);
        var account = repository.lockPendingAccount(email);
        if (account == null || account.verified()) return;
        if (account.sentAt() != null && account.sentAt().toInstant().plusSeconds(60).isAfter(clock.instant())) return;
        send(account.id(), account.firstName(), email);
    }

    private void send(long id, String firstName, String email) {
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        repository.save(id, digest(token), clock.instant());
        mailer.orElseThrow().send(email, firstName, baseUrl + "/verify-email?token=" + token);
    }

    public Result inspect(String token) { return result(find(token, false)); }

    @Transactional
    public Result verify(String token) {
        var saved = find(token, true);
        var result = result(saved);
        if (result != Result.PENDING) return result;
        repository.consume(saved.patientId(), clock.instant());
        return Result.VERIFIED;
    }

    private VerificationRepository.Token find(String token, boolean lock) {
        if (token == null || !token.matches("[A-Za-z0-9_-]{43}")) return null;
        return repository.find(digest(token), lock);
    }

    private Result result(VerificationRepository.Token token) {
        if (token == null) return Result.INVALID;
        if (token.used()) return Result.USED;
        if (!token.expiresAt().isAfter(clock.instant())) return Result.EXPIRED;
        return Result.PENDING;
    }

    static String digest(String token) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8))); }
        catch (NoSuchAlgorithmException exception) { throw new IllegalStateException("SHA-256 unavailable"); }
    }

    public enum Result { PENDING, VERIFIED, USED, EXPIRED, INVALID }
}
