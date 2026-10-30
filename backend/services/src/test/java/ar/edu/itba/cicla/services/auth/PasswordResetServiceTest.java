package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetDao;
import ar.edu.itba.cicla.interfaces.mail.PasswordResetMailer;
import ar.edu.itba.cicla.model.auth.PasswordResetAccount;
import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import ar.edu.itba.cicla.model.auth.PasswordResetToken;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.ArgumentCaptor;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class PasswordResetServiceTest {
    private static final Instant NOW = Instant.parse("2026-10-12T15:00:00Z");
    private static final String TOKEN = "a".repeat(43);
    private static final String HASH = VerificationServiceImpl.digest(TOKEN);
    private final PasswordResetDao dao = mock(PasswordResetDao.class);
    private final PasswordHasher encoder = mock(PasswordHasher.class);
    private final PasswordResetMailer mailer = mock(PasswordResetMailer.class);
    private final Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);

    @Test
    void sendsRandomTokensAndStoresOnlyTheirDigests() {
        when(dao.lockAccount("ana@example.com")).thenReturn(Optional.of(account(null)));
        var service = service();
        service.request(" ANA@example.com ");
        service.request("ana@example.com");

        var hashes = ArgumentCaptor.forClass(String.class);
        var links = ArgumentCaptor.forClass(String.class);
        verify(dao, times(2)).save(eq(7L), hashes.capture(), eq(NOW), eq(NOW.plusSeconds(1800)));
        verify(mailer, times(2)).send(eq("ana@example.com"), eq("Ana"), links.capture());
        for (int i = 0; i < 2; i++) {
            String link = links.getAllValues().get(i);
            assertTrue(link.startsWith("https://cicla.example/reset-password?token="));
            String token = link.substring(link.indexOf("token=") + 6);
            assertTrue(token.matches("[A-Za-z0-9_-]{43}"));
            assertEquals(VerificationServiceImpl.digest(token), hashes.getAllValues().get(i));
            assertNotEquals(token, hashes.getAllValues().get(i));
        }
        assertNotEquals(links.getAllValues().get(0), links.getAllValues().get(1));
    }

    @Test
    void unknownAccountsAndCooldownDoNotSendEmails() {
        when(dao.lockAccount("missing@example.com")).thenReturn(Optional.empty());
        when(dao.lockAccount("ana@example.com")).thenReturn(Optional.of(account(NOW.minusSeconds(59))));
        service().request("missing@example.com");
        service().request("ana@example.com");
        verifyNoInteractions(mailer, encoder);
        verify(dao, never()).save(anyLong(), anyString(), any(), any());
    }

    @Test
    void cooldownAllowsResendAtExactlySixtySeconds() {
        when(dao.lockAccount("ana@example.com")).thenReturn(Optional.of(account(NOW.minusSeconds(60))));
        service().request("ana@example.com");
        verify(mailer).send(eq("ana@example.com"), eq("Ana"), anyString());
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {" ", "invalid", "ana@", "ana@example.com\nother@example.com"})
    void invalidEmailsFailBeforePersistence(String email) {
        var error = assertThrows(RegistrationException.class, () -> service().request(email));
        assertEquals("VALIDATION_ERROR", error.code());
        assertTrue(error.fieldErrors().containsKey("email"));
        verifyNoInteractions(dao, mailer, encoder);
    }

    @Test
    void rejectsOverlongEmails() {
        assertThrows(RegistrationException.class, () -> service().request("a".repeat(255) + "@example.com"));
        verifyNoInteractions(dao, mailer);
    }

    @Test
    void missingMailerFailsWithoutLookingUpAccount() {
        var service = new PasswordResetServiceImpl(dao, encoder, Optional.empty(), clock, "https://cicla.example", mock(org.springframework.transaction.PlatformTransactionManager.class));
        var error = assertThrows(RegistrationException.class, () -> service.request("ana@example.com"));
        assertEquals("MAIL_NOT_CONFIGURED", error.code());
        verifyNoInteractions(dao);
    }

    @Test
    void mailFailureDoesNotUndoReservationOrRevealTheAccount() {
        when(dao.lockAccount("ana@example.com")).thenReturn(Optional.of(account(null)));
        var failure = new RegistrationException("MAIL_SEND_FAILED", "No pudimos enviar el correo.", java.util.Map.of());
        doThrow(failure).when(mailer).send(anyString(), anyString(), anyString());
        assertDoesNotThrow(() -> service().request("ana@example.com"));
        verify(dao).save(eq(7L), anyString(), eq(NOW), eq(NOW.plusSeconds(1800)));
    }

    @Test
    void inspectionNeverConsumesToken() {
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW.plusSeconds(1), false)));
        assertEquals(PasswordResetResult.PENDING, service().inspect(TOKEN));
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW, false)));
        assertEquals(PasswordResetResult.EXPIRED, service().inspect(TOKEN));
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW.minusSeconds(1), true)));
        assertEquals(PasswordResetResult.USED, service().inspect(TOKEN));
        when(dao.find(HASH)).thenReturn(Optional.empty());
        assertEquals(PasswordResetResult.INVALID, service().inspect(TOKEN));
        verify(dao, never()).resetPassword(anyString(), anyString(), any());
        verifyNoInteractions(encoder, mailer);
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {"bad-token", "a b", "<script>"})
    void malformedTokensNeverReachPersistence(String token) {
        assertEquals(PasswordResetResult.INVALID, service().inspect(token));
        assertEquals(PasswordResetResult.INVALID, service().reset(token, "Secure choice 9!"));
        verifyNoInteractions(dao, encoder);
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {" ", "short", "password123", " P@ssw0rd! "})
    void invalidPasswordsDoNotConsumeValidToken(String password) {
        pending();
        var error = assertThrows(RegistrationException.class, () -> service().reset(TOKEN, password));
        assertEquals("VALIDATION_ERROR", error.code());
        assertTrue(error.fieldErrors().containsKey("password"));
        verify(dao, never()).resetPassword(anyString(), anyString(), any());
        verifyNoInteractions(encoder);
    }

    @Test
    void acceptsPasswordBoundariesAndPreservesWhitespace() {
        pending();
        when(encoder.encode(anyString())).thenReturn("encoded-password");
        when(dao.resetPassword(HASH, "encoded-password", NOW)).thenReturn(true);
        for (String password : new String[]{"Blue9!xy", "x".repeat(128), "  Secure choice 9!  "}) {
            assertEquals(PasswordResetResult.RESET, service().reset(TOKEN, password));
            verify(encoder).encode(password);
        }
        assertThrows(RegistrationException.class, () -> service().reset(TOKEN, "x".repeat(129)));
        verify(dao, times(3)).resetPassword(HASH, "encoded-password", NOW);
    }

    @Test
    void expiredOrUsedTokensNeverHashPassword() {
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW, false)));
        assertEquals(PasswordResetResult.EXPIRED, service().reset(TOKEN, "Secure choice 9!"));
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW.plusSeconds(10), true)));
        assertEquals(PasswordResetResult.USED, service().reset(TOKEN, "Secure choice 9!"));
        verifyNoInteractions(encoder);
        verify(dao, never()).resetPassword(anyString(), anyString(), any());
    }

    @Test
    void failedAtomicResetDoesNotReportSuccessWhenAnotherRequestConsumedToken() {
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW.plusSeconds(10), false)),
                Optional.of(new PasswordResetToken(7L, NOW.plusSeconds(10), true)));
        when(encoder.encode(anyString())).thenReturn("encoded-password");
        assertEquals(PasswordResetResult.USED, service().reset(TOKEN, "Secure choice 9!"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"http://cicla.example", "https://user@cicla.example", "https://cicla.example/path",
            "https://cicla.example?query=1", "https://cicla.example#fragment", "file:///tmp"})
    void rejectsUnsafeLinkOrigins(String origin) {
        assertThrows(IllegalArgumentException.class,
                () -> new PasswordResetServiceImpl(dao, encoder, Optional.of(mailer), clock, origin, mock(org.springframework.transaction.PlatformTransactionManager.class)));
    }

    private void pending() {
        when(dao.find(HASH)).thenReturn(Optional.of(new PasswordResetToken(7L, NOW.plusSeconds(1800), false)));
    }

    private PasswordResetAccount account(Instant sentAt) {
        return new PasswordResetAccount(7L, "Ana", false, sentAt);
    }

    private PasswordResetServiceImpl service() {
        return new PasswordResetServiceImpl(dao, encoder, Optional.of(mailer), clock, "https://cicla.example/", mock(org.springframework.transaction.PlatformTransactionManager.class));
    }
}
