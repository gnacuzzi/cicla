package ar.edu.itba.cicla.persistence.auth;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;

@Testcontainers
class SessionJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    private static final Instant NOW = Instant.parse("2026-10-31T12:00:00Z");

    private JdbcTemplate jdbc;
    private SessionJdbcDao dao;
    private long patientId;

    @BeforeEach
    void setup() {
        var source = new DriverManagerDataSource(
                postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        Flyway.configure().dataSource(source).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(source).load().migrate();
        jdbc = new JdbcTemplate(source);
        dao = new SessionJdbcDao(jdbc);
        patientId = new PatientAccountJdbcDao(jdbc).create(
                "Ana", "Pérez", LocalDate.of(2000, 1, 1), "ana@example.com", "password-hash");
    }

    @Test
    void deletesExpiredSessionsInBatchesAndPreservesTheValidBoundary() {
        insertSession(hash(1), NOW.minusSeconds(60));
        insertSession(hash(2), NOW.minusSeconds(1));
        insertSession(hash(3), NOW);
        insertSession(hash(4), NOW.plusSeconds(1));

        assertEquals(2, dao.deleteExpiredBefore(NOW, 2));
        assertEquals(1, dao.deleteExpiredBefore(NOW, 2));
        assertEquals(0, dao.deleteExpiredBefore(NOW, 2));

        assertEquals(1, sessionCount());
        assertEquals(hash(4), jdbc.queryForObject(
                "SELECT token_hash FROM patient_sessions", String.class).trim());
    }

    @Test
    void concurrentPurgersShareExpiredWorkWithoutDuplicatingIt() throws Exception {
        for (int index = 1; index <= 12; index++) {
            insertSession(hash(index), NOW.minusSeconds(index));
        }
        var start = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(2)) {
            var first = executor.submit(() -> {
                await(start);
                return new SessionJdbcDao(jdbc).deleteExpiredBefore(NOW, 6);
            });
            var second = executor.submit(() -> {
                await(start);
                return new SessionJdbcDao(jdbc).deleteExpiredBefore(NOW, 6);
            });
            start.countDown();

            assertEquals(12, first.get(10, TimeUnit.SECONDS) + second.get(10, TimeUnit.SECONDS));
        }
        assertEquals(0, sessionCount());
    }

    @Test
    void purgeCoexistsWithSessionCreationAndRevocation() throws Exception {
        insertSession(hash(1), NOW.minusSeconds(1));
        insertSession(hash(2), NOW.plusSeconds(3600));
        var start = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(3)) {
            var purge = executor.submit(() -> {
                await(start);
                return new SessionJdbcDao(jdbc).deleteExpiredBefore(NOW, 10);
            });
            var create = executor.submit(() -> {
                await(start);
                return new SessionJdbcDao(jdbc).createIfCredentialsMatch(
                        hash(3), patientId, "password-hash", NOW, NOW.plusSeconds(7200));
            });
            var revoke = executor.submit(() -> {
                await(start);
                new SessionJdbcDao(jdbc).revoke(hash(2));
                return null;
            });
            start.countDown();

            assertEquals(1, purge.get(10, TimeUnit.SECONDS));
            assertTrue(create.get(10, TimeUnit.SECONDS));
            revoke.get(10, TimeUnit.SECONDS);
        }
        assertEquals(1, sessionCount());
        assertEquals(hash(3), jdbc.queryForObject(
                "SELECT token_hash FROM patient_sessions", String.class).trim());
    }

    @Test
    void rejectsNonPositiveBatchSizes() {
        assertThrows(IllegalArgumentException.class,
                () -> dao.deleteExpiredBefore(NOW, 0));
    }

    private void insertSession(String hash, Instant expiresAt) {
        jdbc.update("""
                INSERT INTO patient_sessions(token_hash, patient_id, created_at, expires_at)
                VALUES (?, ?, ?, ?)
                """, hash, patientId, Timestamp.from(NOW.minusSeconds(86400)),
                Timestamp.from(expiresAt));
    }

    private int sessionCount() {
        return jdbc.queryForObject("SELECT count(*) FROM patient_sessions", Integer.class);
    }

    private static String hash(int value) {
        return String.format("%064d", value);
    }

    private static void await(CountDownLatch latch) {
        try {
            if (!latch.await(10, TimeUnit.SECONDS)) throw new AssertionError("Timed out waiting for test barrier");
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new AssertionError("Interrupted while waiting for test barrier", exception);
        }
    }
}
