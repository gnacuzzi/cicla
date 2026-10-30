package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.VerificationDao;
import ar.edu.itba.cicla.interfaces.mail.VerificationMailer;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class InitialVerificationTest {
    private static final Instant NOW = Instant.parse("2026-10-30T12:00:00Z");
    private final VerificationDao dao = mock(VerificationDao.class);
    private final VerificationMailer mailer = mock(VerificationMailer.class);
    private final Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);
    private final VerificationServiceImpl service = new VerificationServiceImpl(dao, Optional.of(mailer), clock,
            "http://127.0.0.1:8080", mock(org.springframework.transaction.PlatformTransactionManager.class));

    @Test
    void preparationOnlySavesDigestAndDeliveryDoesNotWriteToDatabase() {
        var email = service.prepareInitial(5L, "Ana", "ana@example.com").orElseThrow();
        String token = email.link().split("token=")[1];
        assertTrue(token.matches("[A-Za-z0-9_-]{43}"));
        verify(dao).save(5L, VerificationServiceImpl.digest(token), NOW, NOW.plusSeconds(86400));
        verifyNoInteractions(mailer);
        assertEquals("VerificationEmail[redacted]", email.toString());
        clearInvocations(dao);
        assertTrue(service.sendInitial(email));
        verify(mailer).send(email.email(), email.firstName(), email.link());
        verifyNoInteractions(dao);
    }

    @Test
    void unexpectedMailerFailureBecomesRecoverableWithoutLeakingProviderDetails() {
        var email = service.prepareInitial(5L, "Ana", "ana@example.com").orElseThrow();
        doThrow(new IllegalStateException("Synthetic provider failure"))
                .when(mailer).send(anyString(), anyString(), anyString());
        clearInvocations(dao);
        assertFalse(service.sendInitial(email));
        verifyNoInteractions(dao);
    }

    @Test
    void withoutSmtpDoesNotIssueAnUnsendableToken() {
        var local = new VerificationServiceImpl(dao, Optional.empty(), clock, "http://127.0.0.1:8080", mock(org.springframework.transaction.PlatformTransactionManager.class));
        assertTrue(local.prepareInitial(5L, "Ana", "ana@example.com").isEmpty());
        verifyNoInteractions(dao, mailer);
    }
}
