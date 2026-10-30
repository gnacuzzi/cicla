package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.auth.VerificationService;
import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.interfaces.auth.VerificationDao;
import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.services.auth.RegistrationServiceImpl;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import ar.edu.itba.cicla.services.auth.VerificationServiceImpl;
import ar.edu.itba.cicla.model.auth.VerificationResult;
import ar.edu.itba.cicla.interfaces.mail.VerificationMailer;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.concurrent.*;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
class VerificationIntegrationTest {
    @Container static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @DynamicPropertySource
    static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.datasource.username", postgres::getUsername);
        registry.add("spring.datasource.password", postgres::getPassword);
    }
    @Autowired RegistrationService registration;
    @Autowired VerificationService service;
    @Autowired JdbcTemplate jdbc;
    @Autowired MockMvc mvc;
    @Autowired PlatformTransactionManager transactionManager;
    @Autowired PatientAccountDao accounts;
    @Autowired VerificationDao verifications;
    @Autowired PasswordHasher hasher;
    @MockitoBean VerificationMailer mailer;
    @MockitoBean Clock clock;
    private static final Instant NOW = Instant.parse("2026-10-10T12:00:00Z");

    @BeforeEach
    void setup() {
        jdbc.update("DELETE FROM patient_accounts");
        jdbc.update("DELETE FROM patients WHERE id <> 1");
        when(clock.instant()).thenReturn(NOW);
        when(clock.millis()).thenReturn(NOW.toEpochMilli());
        when(clock.getZone()).thenReturn(ZoneOffset.UTC);
    }

    private RegistrationData request() {
        return new RegistrationData("Ana", "Pérez", "ana@example.com",
                LocalDate.of(2000, 3, 15), "Luna sobre el rio 42!");
    }

    private String register() {
        var account = registration.register(request());
        assertTrue(account.verificationEmailSent());
        var link = org.mockito.ArgumentCaptor.forClass(String.class);
        verify(mailer).send(eq("ana@example.com"), eq("Ana"), link.capture());
        return link.getValue().substring(link.getValue().indexOf("token=") + 6);
    }

    @Test
    void persistsOnlyTokenHashAndLandingDoesNotConsumeIt() throws Exception {
        String token = register();
        assertEquals(43, token.length());
        assertEquals(VerificationServiceImpl.digest(token), jdbc.queryForObject(
                "SELECT token_hash FROM patient_email_verifications", String.class));
        assertEquals(VerificationResult.PENDING, service.inspect(token));
        mvc.perform(get("/verify-email").param("token", token))
                .andExpect(status().isOk()).andExpect(content().string(org.hamcrest.Matchers.containsString("Verificar email")))
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(header().string("Referrer-Policy", "no-referrer"));
        assertNull(jdbc.queryForObject("SELECT email_verified_at FROM patient_accounts", java.time.OffsetDateTime.class));
        mvc.perform(post("/verify-email").contentType("application/x-www-form-urlencoded").param("token", token))
                .andExpect(status().isOk()).andExpect(content().string(org.hamcrest.Matchers.containsString("Tu email fue verificado")));
        assertNotNull(jdbc.queryForObject("SELECT email_verified_at FROM patient_accounts", java.time.OffsetDateTime.class));
        assertEquals(VerificationResult.USED, service.verify(token));
    }

    @Test
    void expiredAndInvalidTokensCannotConfirmAccount() throws Exception {
        String token = register();
        when(clock.instant()).thenReturn(NOW.plusSeconds(86400));
        assertEquals(VerificationResult.EXPIRED, service.verify(token));
        mvc.perform(post("/verify-email").contentType("application/x-www-form-urlencoded").param("token", token))
                .andExpect(status().isGone());
        assertEquals(VerificationResult.INVALID, service.verify("x".repeat(43)));
        assertEquals(VerificationResult.INVALID, service.verify("<script>"));
        assertNull(jdbc.queryForObject("SELECT email_verified_at FROM patient_accounts", java.time.OffsetDateTime.class));
    }

    @Test
    void resendThrottlesAndReplacesTokenWithoutRevealingAccountExistence() throws Exception {
        String old = register();
        service.resend(" ANA@EXAMPLE.COM ");
        verify(mailer, times(1)).send(anyString(), anyString(), anyString());
        when(clock.instant()).thenReturn(NOW.plusSeconds(61));
        service.resend(" ANA@EXAMPLE.COM ");
        var links = org.mockito.ArgumentCaptor.forClass(String.class);
        verify(mailer, times(2)).send(anyString(), anyString(), links.capture());
        String current = links.getAllValues().getLast().split("token=")[1];
        assertNotEquals(old, current);
        assertEquals(VerificationResult.INVALID, service.verify(old));
        assertEquals(VerificationResult.VERIFIED, service.verify(current));
        service.resend("ana@example.com");
        service.resend("unknown@example.com");
        verify(mailer, times(2)).send(anyString(), anyString(), anyString());
        var first = mvc.perform(post("/api/auth/resend-verification").contentType("application/json")
                .content("{\"email\":\"ana@example.com\"}")).andExpect(status().isAccepted()).andReturn();
        var second = mvc.perform(post("/api/auth/resend-verification").contentType("application/json")
                .content("{\"email\":\"unknown@example.com\"}")).andExpect(status().isAccepted()).andReturn();
        assertEquals(first.getResponse().getContentAsString(), second.getResponse().getContentAsString());
    }

    @Test
    void failedInitialSendKeepsAccountAndTokenAndAllowsResendAfterCooldown() throws Exception {
        doThrow(new RegistrationException("MAIL_SEND_FAILED", "Synthetic SMTP failure", java.util.Map.of()))
                .when(mailer).send(anyString(), anyString(), anyString());
        mvc.perform(post("/api/auth/register").contentType("application/json").content("""
                {"firstName":"Ana","lastName":"Pérez","email":"ana@example.com",
                 "birthDate":"2000-03-15","password":"Luna sobre el rio 42!"}
                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("PENDING_VERIFICATION"))
                .andExpect(jsonPath("$.verificationEmailSent").value(false))
                .andExpect(jsonPath("$.token").doesNotExist())
                .andExpect(jsonPath("$.link").doesNotExist())
                .andExpect(jsonPath("$.passwordHash").doesNotExist());
        assertEquals(2, jdbc.queryForObject("SELECT count(*) FROM patients", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_email_verifications", Integer.class));
        assertNull(jdbc.queryForObject("SELECT email_verified_at FROM patient_accounts", java.time.OffsetDateTime.class));
        // El intento fallido reserva el cooldown actual de 60 s; no exige otra alta.
        reset(mailer);
        service.resend("ana@example.com");
        verifyNoInteractions(mailer);
        when(clock.instant()).thenReturn(NOW.plusSeconds(61));
        service.resend("ana@example.com");
        var link = org.mockito.ArgumentCaptor.forClass(String.class);
        verify(mailer).send(eq("ana@example.com"), eq("Ana"), link.capture());
        assertEquals(VerificationResult.VERIFIED, service.verify(link.getValue().split("token=")[1]));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
    }

    @Test
    void slowInitialSmtpSeesCommittedDataAndDoesNotKeepAccountLocked() throws Exception {
        var sending = new CountDownLatch(1);
        var release = new CountDownLatch(1);
        doAnswer(invocation -> {
            assertFalse(TransactionSynchronizationManager.isActualTransactionActive());
            assertFalse(TransactionSynchronizationManager.hasResource(jdbc.getDataSource()));
            sending.countDown();
            assertTrue(release.await(10, TimeUnit.SECONDS));
            return null;
        }).when(mailer).send(anyString(), anyString(), anyString());
        try (var pool = Executors.newSingleThreadExecutor()) {
            var registrationResult = pool.submit(() -> registration.register(request()));
            try {
                assertTrue(sending.await(10, TimeUnit.SECONDS));
                assertFalse(registrationResult.isDone());
                // Otra conexión ve ambas filas y puede tomar el lock durante el envío lento.
                new TransactionTemplate(transactionManager).executeWithoutResult(status -> {
                    jdbc.execute("SET LOCAL lock_timeout = '1s'");
                    assertEquals(1, jdbc.queryForList("""
                            SELECT patient_id FROM patient_accounts
                            WHERE email = 'ana@example.com' FOR UPDATE
                            """, Long.class).size());
                    assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_email_verifications", Integer.class));
                });
            } finally {
                release.countDown();
            }
            assertTrue(registrationResult.get(10, TimeUnit.SECONDS).verificationEmailSent());
        }
    }

    @Test
    void failureAtCommitRollsBackAccountAndTokenWithoutSending() {
        jdbc.execute("""
                CREATE FUNCTION reject_initial_token_commit() RETURNS trigger AS $$
                BEGIN RAISE EXCEPTION 'Synthetic commit failure'; END;
                $$ LANGUAGE plpgsql
                """);
        jdbc.execute("""
                CREATE CONSTRAINT TRIGGER reject_initial_token_commit
                AFTER INSERT ON patient_email_verifications DEFERRABLE INITIALLY DEFERRED
                FOR EACH ROW EXECUTE FUNCTION reject_initial_token_commit()
                """);
        try {
            assertThrows(RuntimeException.class,
                    () -> registration.register(request()));
            assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patients", Integer.class));
            assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
            assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_email_verifications", Integer.class));
            verifyNoInteractions(mailer);
        } finally {
            jdbc.execute("DROP TRIGGER reject_initial_token_commit ON patient_email_verifications");
            jdbc.execute("DROP FUNCTION reject_initial_token_commit()");
        }
    }

    @Test
    void localRegistrationWithoutSmtpStaysPendingAndCanLaterRequestVerification() {
        var localVerification = new VerificationServiceImpl(verifications, java.util.Optional.empty(), clock,
                "http://127.0.0.1:8080");
        var localRegistration = new RegistrationServiceImpl(accounts, hasher, clock, localVerification, transactionManager);
        var account = localRegistration.register(request());
        assertEquals("PENDING_VERIFICATION", account.status());
        assertFalse(account.verificationEmailSent());
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_email_verifications", Integer.class));
        verifyNoInteractions(mailer);
        service.resend("ana@example.com");
        verify(mailer).send(eq("ana@example.com"), eq("Ana"), anyString());
    }

    @Test
    void registrationAndDeliveryRefuseAnAmbientTransaction() {
        var transactions = new TransactionTemplate(transactionManager);
        assertThrows(org.springframework.transaction.IllegalTransactionStateException.class,
                () -> transactions.execute(status -> registration.register(request())));
        assertThrows(org.springframework.transaction.IllegalTransactionStateException.class,
                () -> service.prepareInitial(1L, "Ana", "ana@example.com"));
        assertThrows(org.springframework.transaction.IllegalTransactionStateException.class,
                () -> transactions.execute(status -> service.sendInitial(
                        new ar.edu.itba.cicla.model.auth.VerificationEmail("ana@example.com", "Ana", "synthetic"))));
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
        verifyNoInteractions(mailer);
    }

    @Test
    void failedResendStillPreservesOldLinkUntilStep06() {
        String old = register();
        when(clock.instant()).thenReturn(NOW.plusSeconds(61));
        doThrow(new RegistrationException("MAIL_SEND_FAILED", "Synthetic SMTP failure", java.util.Map.of()))
                .when(mailer).send(anyString(), anyString(), anyString());
        assertThrows(RegistrationException.class, () -> service.resend("ana@example.com"));
        assertEquals(VerificationResult.PENDING, service.inspect(old));
    }

    @Test
    void simultaneousResendsRespectTheAccountCooldown() throws Exception {
        register();
        clearInvocations(mailer);
        when(clock.instant()).thenReturn(NOW.plusSeconds(61));
        var sending = new CountDownLatch(1);
        var release = new CountDownLatch(1);
        doAnswer(invocation -> {
            sending.countDown();
            assertTrue(release.await(10, TimeUnit.SECONDS));
            return null;
        }).when(mailer).send(anyString(), anyString(), anyString());
        try (var pool = Executors.newFixedThreadPool(2)) {
            var first = pool.submit(() -> service.resend("ana@example.com"));
            assertTrue(sending.await(5, TimeUnit.SECONDS));
            var second = pool.submit(() -> service.resend("ana@example.com"));
            try {
                org.awaitility.Awaitility.await().atMost(5, TimeUnit.SECONDS).until(() ->
                        jdbc.queryForObject("""
                                SELECT count(*) FROM pg_stat_activity WHERE datname = current_database()
                                AND wait_event_type = 'Lock' AND query LIKE '%patient_accounts%'
                                """, Integer.class) > 0);
            } finally {
                release.countDown();
            }
            first.get(10, TimeUnit.SECONDS);
            second.get(10, TimeUnit.SECONDS);
        }
        verify(mailer, times(1)).send(anyString(), anyString(), anyString());
    }

    @Test
    void simultaneousConfirmationConsumesTokenOnlyOnce() throws Exception {
        String token = register();
        var start = new CountDownLatch(1);
        try (var pool = Executors.newFixedThreadPool(2)) {
            Callable<VerificationResult> confirm = () -> { start.await(); return service.verify(token); };
            var first = pool.submit(confirm);
            var second = pool.submit(confirm);
            start.countDown();
            var results = java.util.Set.of(first.get(10, TimeUnit.SECONDS), second.get(10, TimeUnit.SECONDS));
            assertEquals(java.util.Set.of(VerificationResult.VERIFIED, VerificationResult.USED), results);
        }
    }
}
