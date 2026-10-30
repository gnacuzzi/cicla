package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.interfaces.auth.SessionDao;
import ar.edu.itba.cicla.model.auth.AccountCredentials;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class LoginServiceTest {
    private static final Instant NOW = Instant.parse("2026-10-29T12:00:00Z");
    private static final String PASSWORD = "Luna sobre el rio 42!";

    private final SessionDao sessions = mock(SessionDao.class);
    private final PasswordHasher hasher = mock(PasswordHasher.class);

    @Test
    void rejectsLoginWhenCredentialsChangeBeforeSessionCreation() {
        var service = service();
        when(sessions.findAccount("ana@example.com")).thenReturn(Optional.of(credentials()));
        when(hasher.matches(PASSWORD, "old-hash")).thenReturn(true);
        when(sessions.createIfCredentialsMatch(anyString(), eq(7L), eq("old-hash"),
                eq(NOW), eq(NOW.plus(Duration.ofDays(30))))).thenReturn(false);

        var exception = assertThrows(RegistrationException.class,
                () -> service.login(new LoginCredentials("ana@example.com", PASSWORD)));

        assertEquals("INVALID_CREDENTIALS", exception.code());
        verify(sessions, never()).upgradeHash(anyLong(), anyString(), anyString());
    }

    @Test
    void upgradesTheHashOnlyAfterGuardedSessionCreation() {
        when(hasher.encode(any())).thenReturn("dummy-hash", "upgraded-hash");
        var service = new LoginServiceImpl(sessions, hasher,
                Clock.fixed(NOW, ZoneOffset.UTC), Duration.ofDays(30));
        when(sessions.findAccount("ana@example.com")).thenReturn(Optional.of(credentials()));
        when(hasher.matches(PASSWORD, "old-hash")).thenReturn(true);
        when(hasher.upgradeEncoding("old-hash")).thenReturn(true);
        when(sessions.createIfCredentialsMatch(anyString(), eq(7L), eq("old-hash"),
                eq(NOW), eq(NOW.plus(Duration.ofDays(30))))).thenReturn(true);

        service.login(new LoginCredentials("ana@example.com", PASSWORD));

        InOrder order = inOrder(sessions);
        order.verify(sessions).createIfCredentialsMatch(anyString(), eq(7L), eq("old-hash"),
                eq(NOW), eq(NOW.plus(Duration.ofDays(30))));
        order.verify(sessions).upgradeHash(7L, "old-hash", "upgraded-hash");
    }

    private LoginServiceImpl service() {
        when(hasher.encode(any())).thenReturn("dummy-hash");
        return new LoginServiceImpl(sessions, hasher,
                Clock.fixed(NOW, ZoneOffset.UTC), Duration.ofDays(30));
    }

    private static AccountCredentials credentials() {
        return new AccountCredentials(new PatientAccount(7L, "Ana", "Pérez",
                "ana@example.com", null, "VERIFIED"), "old-hash");
    }
}
