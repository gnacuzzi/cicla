package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordResetDao;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetService;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.auth.VerificationDao;
import ar.edu.itba.cicla.interfaces.auth.VerificationService;
import ar.edu.itba.cicla.interfaces.mail.PasswordResetMailer;
import ar.edu.itba.cicla.interfaces.mail.VerificationMailer;
import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.model.auth.VerificationResult;
import ar.edu.itba.cicla.services.auth.VerificationServiceImpl;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;
import java.util.stream.Stream;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.EnumSource;
import org.junit.jupiter.params.provider.MethodSource;
import org.mockito.invocation.InvocationOnMock;
import org.mockito.stubbing.Answer;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
class AuthMailRecoveryIntegrationTest {
    @Container static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @DynamicPropertySource static void database(DynamicPropertyRegistry properties) {
        properties.add("spring.datasource.url", postgres::getJdbcUrl);
        properties.add("spring.datasource.username", postgres::getUsername);
        properties.add("spring.datasource.password", postgres::getPassword);
    }
    private static final String EMAIL = "ana@example.test";
    private static final Instant NOW = Instant.parse("2026-10-30T12:00:00Z");
    private static final AtomicLong RATE_TIME = new AtomicLong();
    private final AtomicReference<Instant> time = new AtomicReference<>(NOW);
    private final List<String> verificationTokens = new CopyOnWriteArrayList<>();
    private final List<String> resetTokens = new CopyOnWriteArrayList<>();
    @Autowired RegistrationService registration;
    @Autowired VerificationService verification;
    @Autowired PasswordResetService resets;
    @Autowired VerificationDao verificationDao;
    @Autowired PasswordResetDao resetDao;
    @Autowired JdbcTemplate jdbc;
    @Autowired PlatformTransactionManager transactionManager;
    @Autowired MockMvc mvc;
    @MockitoBean VerificationMailer verificationMailer;
    @MockitoBean PasswordResetMailer resetMailer;
    @MockitoBean Clock clock;
    private long patientId;

    enum Flow {
        VERIFICATION("/api/auth/resend-verification", "patient_email_verifications", 86400),
        RESET("/api/auth/forgot-password", "patient_password_resets", 1800);
        final String path;
        final String table;
        final int lifetime;
        Flow(String path, String table, int lifetime) {
            this.path = path;
            this.table = table;
            this.lifetime = lifetime;
        }
    }

    @BeforeEach void fixture() {
        jdbc.update("DELETE FROM patient_accounts");
        jdbc.update("DELETE FROM patients WHERE id <> 1");
        when(clock.instant()).thenAnswer(ignored -> time.get());
        when(clock.millis()).thenReturn(RATE_TIME.addAndGet(900_001));
        when(clock.getZone()).thenReturn(ZoneOffset.UTC);
        for (var flow : Flow.values()) successfulTransport(flow);
        patientId = registration.register(new RegistrationData("Ana", "Sintética", EMAIL,
                LocalDate.of(2000, 1, 1), "Synthetic choice 42!")).id();
        time.set(NOW.plusSeconds(60));
    }

    @ParameterizedTest @EnumSource(Flow.class)
    void failedDeliveryCommitsReplacementReturnsGenericResponseAndRecoversAtSixtySeconds(Flow flow) throws Exception {
        issue(flow);
        String old = latest(flow);
        time.set(NOW.plusSeconds(120));
        transport(flow, invocation -> {
            record(flow, invocation);
            throw new RegistrationException("MAIL_SEND_FAILED", "Synthetic mail failure", Map.of());
        });
        String failedResponse = request(flow, EMAIL);
        String failed = latest(flow);
        assertEquals("INVALID", inspect(flow, old));
        assertEquals("PENDING", inspect(flow, failed));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM " + flow.table, Integer.class));
        int attempts = tokens(flow).size();
        assertEquals(failedResponse, request(flow, "unknown@example.test"));
        issue(flow);
        time.set(NOW.plusSeconds(179));
        issue(flow);
        assertEquals(attempts, tokens(flow).size());
        time.set(NOW.plusSeconds(180));
        successfulTransport(flow);
        assertEquals(failedResponse, request(flow, EMAIL));
        assertEquals(attempts + 1, tokens(flow).size());
        assertEquals("INVALID", inspect(flow, failed));
        assertEquals("PENDING", inspect(flow, latest(flow)));
    }

    @ParameterizedTest @EnumSource(Flow.class)
    void slowDeliveryReleasesAccountLockAndConcurrentRequestObservesCommittedCooldown(Flow flow) throws Exception {
        var sending = new CountDownLatch(1);
        var release = new CountDownLatch(1);
        int previous = tokens(flow).size();
        transport(flow, invocation -> {
            record(flow, invocation);
            assertFalse(TransactionSynchronizationManager.isActualTransactionActive());
            assertFalse(TransactionSynchronizationManager.hasResource(jdbc.getDataSource()));
            sending.countDown();
            await(release);
            return null;
        });
        try (var pool = Executors.newFixedThreadPool(2)) {
            var first = pool.submit(() -> issue(flow));
            try {
                assertTrue(sending.await(10, TimeUnit.SECONDS));
                new TransactionTemplate(transactionManager).executeWithoutResult(status -> {
                    jdbc.execute("SET LOCAL lock_timeout = '1s'");
                    assertEquals(List.of(patientId), jdbc.queryForList(
                            "SELECT patient_id FROM patient_accounts WHERE email = ? FOR UPDATE", Long.class, EMAIL));
                    assertEquals(VerificationServiceImpl.digest(latest(flow)), jdbc.queryForObject(
                            "SELECT token_hash FROM " + flow.table + " WHERE patient_id = ?", String.class, patientId));
                });
                var second = pool.submit(() -> issue(flow));
                second.get(5, TimeUnit.SECONDS); // Debe terminar aunque el primer SMTP siga bloqueado.
                assertFalse(first.isDone());
                assertEquals(previous + 1, tokens(flow).size());
            } finally {
                release.countDown();
            }
            first.get(10, TimeUnit.SECONDS);
        }
    }

    static Stream<Arguments> lateDeliveries() {
        return Stream.of(Flow.values()).flatMap(flow -> Stream.of(false, true).map(fail -> Arguments.of(flow, fail)));
    }

    @ParameterizedTest @MethodSource("lateDeliveries")
    void oldDeliverySuccessOrFailureCannotOverwriteANewerConsumedToken(Flow flow, boolean failOld) throws Exception {
        var sending = new CountDownLatch(1);
        var release = new CountDownLatch(1);
        var calls = new AtomicInteger();
        var old = new AtomicReference<String>();
        transport(flow, invocation -> {
            String token = record(flow, invocation);
            if (calls.incrementAndGet() == 1) {
                old.set(token);
                sending.countDown();
                await(release);
                if (failOld) throw new IllegalStateException("Synthetic late failure");
            }
            return null;
        });
        try (var pool = Executors.newSingleThreadExecutor()) {
            var first = pool.submit(() -> issue(flow));
            String current;
            try {
                assertTrue(sending.await(10, TimeUnit.SECONDS));
                time.set(NOW.plusSeconds(120));
                issue(flow);
                current = latest(flow);
                assertNotEquals(old.get(), current);
                assertEquals("INVALID", inspect(flow, old.get()));
                consume(flow, current);
            } finally {
                release.countDown();
            }
            first.get(10, TimeUnit.SECONDS);
            assertEquals("USED", inspect(flow, current));
            assertEquals("INVALID", inspect(flow, old.get()));
            assertEquals(VerificationServiceImpl.digest(current), jdbc.queryForObject(
                    "SELECT token_hash FROM " + flow.table + " WHERE patient_id = ?", String.class, patientId));
        }
    }

    @ParameterizedTest @EnumSource(Flow.class)
    void committedReservationAbandonedBeforeSmtpRecoversWithoutRestoringTheOldToken(Flow flow) {
        issue(flow);
        String old = latest(flow);
        String abandoned = "z".repeat(43);
        time.set(NOW.plusSeconds(120));
        new TransactionTemplate(transactionManager).executeWithoutResult(status -> {
            // Simula caída entre commit y SMTP: solo digest/cooldown; no guarda link ni token crudo.
            if (flow == Flow.VERIFICATION) {
                verificationDao.lockPendingAccount(EMAIL);
                verificationDao.save(patientId, VerificationServiceImpl.digest(abandoned), time.get(), time.get().plusSeconds(flow.lifetime));
            } else {
                resetDao.lockAccount(EMAIL);
                resetDao.save(patientId, VerificationServiceImpl.digest(abandoned), time.get(), time.get().plusSeconds(flow.lifetime));
            }
        });
        assertEquals("INVALID", inspect(flow, old));
        int attempts = tokens(flow).size();
        issue(flow);
        assertEquals(attempts, tokens(flow).size());
        time.set(NOW.plusSeconds(180));
        issue(flow);
        assertEquals(attempts + 1, tokens(flow).size());
        assertEquals("INVALID", inspect(flow, abandoned));
        assertEquals("PENDING", inspect(flow, latest(flow)));
    }

    @ParameterizedTest @EnumSource(Flow.class)
    void failedReservationCommitPreservesPreviousTokenAndDoesNotSend(Flow flow) {
        issue(flow);
        String old = latest(flow);
        int attempts = tokens(flow).size();
        time.set(NOW.plusSeconds(120));
        jdbc.execute("""
                CREATE FUNCTION reject_recovery_commit() RETURNS trigger AS $$
                BEGIN RAISE EXCEPTION 'Synthetic commit failure'; END;
                $$ LANGUAGE plpgsql
                """);
        jdbc.execute("CREATE CONSTRAINT TRIGGER reject_recovery_commit AFTER UPDATE ON " + flow.table
                + " DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION reject_recovery_commit()");
        try {
            assertThrows(RuntimeException.class, () -> issue(flow));
            assertEquals(attempts, tokens(flow).size());
            assertEquals("PENDING", inspect(flow, old));
        } finally {
            jdbc.execute("DROP TRIGGER reject_recovery_commit ON " + flow.table);
            jdbc.execute("DROP FUNCTION reject_recovery_commit()");
        }
        issue(flow);
        assertEquals(attempts + 1, tokens(flow).size());
    }

    @ParameterizedTest @EnumSource(Flow.class)
    void outerTransactionIsRejectedBeforeIssuingOrSending(Flow flow) {
        int attempts = tokens(flow).size();
        assertThrows(org.springframework.transaction.IllegalTransactionStateException.class,
                () -> new TransactionTemplate(transactionManager).executeWithoutResult(status -> issue(flow)));
        assertEquals(attempts, tokens(flow).size());
    }

    @ParameterizedTest @EnumSource(Flow.class)
    void newTokensPreserveExpirationAndSingleUse(Flow flow) {
        issue(flow);
        String token = latest(flow);
        Instant issued = time.get();
        assertEquals("PENDING", inspect(flow, token));
        time.set(issued.plusSeconds(flow.lifetime));
        assertEquals("EXPIRED", inspect(flow, token));
        if (flow == Flow.VERIFICATION) assertEquals(VerificationResult.EXPIRED, verification.verify(token));
        else assertEquals(PasswordResetResult.EXPIRED, resets.reset(token, "Another synthetic choice 9!"));
        issue(flow);
        consume(flow, latest(flow));
        assertEquals("USED", inspect(flow, latest(flow)));
    }

    private void consume(Flow flow, String token) {
        if (flow == Flow.VERIFICATION) {
            assertEquals(VerificationResult.VERIFIED, verification.verify(token));
            assertEquals(VerificationResult.USED, verification.verify(token));
        } else {
            // Sesión sintética para comprobar la revocación al consumir el token nuevo.
            jdbc.update("INSERT INTO patient_sessions(token_hash,patient_id,created_at,expires_at) VALUES (?,?,?,?)",
                    "a".repeat(64), patientId, time.get().atOffset(ZoneOffset.UTC), time.get().plusSeconds(3600).atOffset(ZoneOffset.UTC));
            assertEquals(PasswordResetResult.RESET, resets.reset(token, "Another synthetic choice 9!"));
            assertEquals(PasswordResetResult.USED, resets.reset(token, "Another synthetic choice 10!"));
            assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, patientId));
        }
    }

    private String request(Flow flow, String email) throws Exception {
        return mvc.perform(post(flow.path).contentType("application/json").content("{\"email\":\"" + email + "\"}"))
                .andExpect(status().isAccepted()).andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(jsonPath("$.token").doesNotExist()).andExpect(jsonPath("$.link").doesNotExist())
                .andExpect(jsonPath("$.email").doesNotExist()).andReturn().getResponse().getContentAsString();
    }

    private void issue(Flow flow) {
        if (flow == Flow.VERIFICATION) verification.resend(EMAIL);
        else resets.request(EMAIL);
    }

    private String inspect(Flow flow, String token) {
        return flow == Flow.VERIFICATION ? verification.inspect(token).name() : resets.inspect(token).name();
    }

    private List<String> tokens(Flow flow) { return flow == Flow.VERIFICATION ? verificationTokens : resetTokens; }
    private String latest(Flow flow) { return tokens(flow).getLast(); }
    private String record(Flow flow, InvocationOnMock invocation) {
        String token = ((String) invocation.getArgument(2)).split("token=")[1];
        tokens(flow).add(token);
        return token;
    }
    private void successfulTransport(Flow flow) {
        transport(flow, invocation -> { record(flow, invocation); return null; });
    }
    private void transport(Flow flow, Answer<Void> answer) {
        if (flow == Flow.VERIFICATION) doAnswer(answer).when(verificationMailer).send(anyString(), anyString(), anyString());
        else doAnswer(answer).when(resetMailer).send(anyString(), anyString(), anyString());
    }
    private static void await(CountDownLatch latch) throws InterruptedException {
        assertTrue(latch.await(10, TimeUnit.SECONDS), "Synthetic mail barrier timed out");
    }
}
