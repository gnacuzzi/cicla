package ar.edu.itba.cicla.persistence.auth;

import java.time.Instant;
import java.time.LocalDate;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.support.TransactionTemplate;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;

@Testcontainers
class PasswordResetJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    private static final Instant NOW = Instant.parse("2026-10-12T12:00:00Z");
    private static final String HASH = "a".repeat(64);
    private static final String OTHER_HASH = "b".repeat(64);

    private JdbcTemplate jdbc;
    private PasswordResetJdbcDao dao;
    private TransactionTemplate transaction;
    private long patientId;
    private long otherPatientId;

    @BeforeEach
    void setup() {
        var source = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        Flyway.configure().dataSource(source).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(source).load().migrate();
        jdbc = new JdbcTemplate(source);
        dao = new PasswordResetJdbcDao(jdbc);
        transaction = new TransactionTemplate(new DataSourceTransactionManager(source));
        var accounts = new PatientAccountJdbcDao(jdbc);
        patientId = accounts.create("Ana", "Pérez", LocalDate.of(2000, 1, 1), "ana@example.com", "old-hash");
        otherPatientId = accounts.create("Eva", "López", LocalDate.of(2000, 1, 1), "eva@example.com", "other-hash");
    }

    @Test
    void findsAccountAndLatestSendTimeWithoutRequiringVerification() {
        assertTrue(transaction.execute(status -> dao.lockAccount("missing@example.com")).isEmpty());
        var account = transaction.execute(status -> dao.lockAccount("ana@example.com")).orElseThrow();
        assertEquals(patientId, account.patientId());
        assertEquals("Ana", account.firstName());
        assertFalse(account.verified());
        assertNull(account.sentAt());

        save(HASH);
        jdbc.update("UPDATE patient_accounts SET email_verified_at = CURRENT_TIMESTAMP WHERE patient_id = ?", patientId);
        account = transaction.execute(status -> dao.lockAccount("ana@example.com")).orElseThrow();
        assertTrue(account.verified());
        assertEquals(NOW, account.sentAt());
    }

    @Test
    void replacementInvalidatesPreviousTokenAndClearsConsumedState() {
        save(HASH);
        assertTrue(reset(HASH, "new-hash", NOW));
        assertTrue(dao.find(HASH).orElseThrow().used());

        save(OTHER_HASH);

        assertTrue(dao.find(HASH).isEmpty());
        var token = dao.find(OTHER_HASH).orElseThrow();
        assertEquals(patientId, token.patientId());
        assertEquals(NOW.plusSeconds(1800), token.expiresAt());
        assertFalse(token.used());
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_password_resets", Integer.class));
    }

    @Test
    void resetChangesOnlyTargetPasswordAndRevokesOnlyTargetSessionsOnce() {
        save(HASH);
        createSessions();

        assertTrue(reset(HASH, "new-hash", NOW));
        assertFalse(reset(HASH, "replayed-hash", NOW));

        assertEquals("new-hash", password(patientId));
        assertEquals("other-hash", password(otherPatientId));
        assertEquals(0, sessionCount(patientId));
        assertEquals(1, sessionCount(otherPatientId));
        assertNull(jdbc.queryForObject("SELECT email_verified_at FROM patient_accounts WHERE patient_id = ?",
                java.sql.Timestamp.class, patientId));
    }

    @Test
    void invalidAndExpiredTokensDoNotChangePasswordOrSessions() {
        save(HASH);
        createSessions();

        assertFalse(reset(OTHER_HASH, "new-hash", NOW));
        assertFalse(reset(HASH, "new-hash", NOW.plusSeconds(1800)));
        assertFalse(reset(HASH, "new-hash", NOW.plusSeconds(1801)));

        assertEquals("old-hash", password(patientId));
        assertEquals(2, sessionCount(patientId));
        assertFalse(dao.find(HASH).orElseThrow().used());
    }

    @Test
    void rollbackRestoresPasswordTokenAndSessions() {
        save(HASH);
        createSessions();
        transaction.executeWithoutResult(status -> {
            assertTrue(dao.resetPassword(HASH, "new-hash", NOW));
            status.setRollbackOnly();
        });

        assertEquals("old-hash", password(patientId));
        assertEquals(2, sessionCount(patientId));
        assertFalse(dao.find(HASH).orElseThrow().used());
    }

    @Test
    void concurrentResetsConsumeTokenOnlyOnce() throws Exception {
        save(HASH);
        var start = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(2)) {
            var first = executor.submit(() -> {
                start.await();
                return reset(HASH, "first-hash", NOW);
            });
            var second = executor.submit(() -> {
                start.await();
                return reset(HASH, "second-hash", NOW);
            });
            start.countDown();
            boolean firstWon = first.get(10, TimeUnit.SECONDS);
            boolean secondWon = second.get(10, TimeUnit.SECONDS);
            assertNotEquals(firstWon, secondWon);
            assertEquals(firstWon ? "first-hash" : "second-hash", password(patientId));
        }
    }

    @Test
    void passwordResetCommittedAfterCredentialReadRejectsTheStaleSession() throws Exception {
        save(HASH);
        var credentialsRead = new CountDownLatch(1);
        var resetCommitted = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(2)) {
            var login = executor.submit(() -> transaction.execute(status -> {
                var stale = new SessionJdbcDao(jdbc).findAccount("ana@example.com").orElseThrow();
                credentialsRead.countDown();
                await(resetCommitted);
                return new SessionJdbcDao(jdbc).createIfCredentialsMatch(
                        "c".repeat(64), patientId, stale.hash(), NOW, NOW.plusSeconds(3600));
            }));
            var reset = executor.submit(() -> {
                await(credentialsRead);
                try {
                    return reset(HASH, "new-hash", NOW);
                } finally {
                    resetCommitted.countDown();
                }
            });

            assertTrue(reset.get(10, TimeUnit.SECONDS));
            assertFalse(login.get(10, TimeUnit.SECONDS));
        }
        assertEquals("new-hash", password(patientId));
        assertEquals(0, sessionCount(patientId));
    }

    @Test
    void passwordResetRevokesASessionCreatedByAnEarlierConcurrentLogin() throws Exception {
        save(HASH);
        var sessionCreated = new CountDownLatch(1);
        var resetStarted = new CountDownLatch(1);
        var allowLoginCommit = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(2)) {
            var login = executor.submit(() -> transaction.execute(status -> {
                var sessions = new SessionJdbcDao(jdbc);
                var credentials = sessions.findAccount("ana@example.com").orElseThrow();
                boolean created = sessions.createIfCredentialsMatch(
                        "c".repeat(64), patientId, credentials.hash(), NOW, NOW.plusSeconds(3600));
                sessionCreated.countDown();
                await(allowLoginCommit);
                return created;
            }));
            var reset = executor.submit(() -> {
                await(sessionCreated);
                resetStarted.countDown();
                return reset(HASH, "new-hash", NOW);
            });

            assertTrue(resetStarted.await(10, TimeUnit.SECONDS));
            allowLoginCommit.countDown();
            assertTrue(login.get(10, TimeUnit.SECONDS));
            assertTrue(reset.get(10, TimeUnit.SECONDS));
        }
        assertEquals("new-hash", password(patientId));
        assertEquals(0, sessionCount(patientId));
    }

    private void save(String hash) {
        transaction.executeWithoutResult(status -> {
            dao.lockAccount("ana@example.com").orElseThrow();
            dao.save(patientId, hash, NOW, NOW.plusSeconds(1800));
        });
    }

    private boolean reset(String hash, String passwordHash, Instant now) {
        return Boolean.TRUE.equals(transaction.execute(status -> dao.resetPassword(hash, passwordHash, now)));
    }

    private String password(long id) {
        return jdbc.queryForObject("SELECT password_hash FROM patient_accounts WHERE patient_id = ?", String.class, id);
    }

    private int sessionCount(long id) {
        return jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, id);
    }

    private void createSessions() {
        var sessions = new SessionJdbcDao(jdbc);
        assertEquals(Boolean.TRUE, transaction.execute(status -> sessions.createIfCredentialsMatch(
                "c".repeat(64), patientId, password(patientId), NOW, NOW.plusSeconds(3600))));
        assertEquals(Boolean.TRUE, transaction.execute(status -> sessions.createIfCredentialsMatch(
                "d".repeat(64), patientId, password(patientId), NOW, NOW.plusSeconds(3600))));
        assertEquals(Boolean.TRUE, transaction.execute(status -> sessions.createIfCredentialsMatch(
                "e".repeat(64), otherPatientId, password(otherPatientId), NOW, NOW.plusSeconds(3600))));
    }

    private static void await(CountDownLatch latch) {
        try {
            if (!latch.await(10, TimeUnit.SECONDS)) {
                throw new AssertionError("Timed out waiting for test barrier");
            }
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new AssertionError("Interrupted while waiting for test barrier", exception);
        }
    }
}
