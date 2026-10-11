package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import java.time.LocalDate;
import java.util.concurrent.*;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest
@Testcontainers
class RegistrationIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    @DynamicPropertySource
    static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.datasource.username", postgres::getUsername);
        registry.add("spring.datasource.password", postgres::getPassword);
    }

    @Autowired RegistrationService service;
    @Autowired JdbcTemplate jdbc;
    @Autowired PasswordEncoder encoder;

    @BeforeEach
    void clearAccounts() {
        jdbc.update("DELETE FROM patient_accounts");
        jdbc.update("DELETE FROM patients WHERE id <> 1");
    }

    private RegistrationData request(String email) {
        return new RegistrationData("Ana", "Pérez", email, LocalDate.of(2000, 3, 15), "Luna sobre el rio 42!");
    }

    @Test
    void persistsHashAndUnverifiedAccountWithoutChangingDemo() {
        var account = service.register(request(" ANA@EXAMPLE.COM "));
        assertTrue(account.id() > 1);
        assertEquals("ana@example.com", account.email());
        var saved = jdbc.queryForMap("SELECT * FROM patient_accounts WHERE patient_id = ?", account.id());
        assertNull(saved.get("email_verified_at"));
        assertTrue(((String) saved.get("password_hash")).startsWith("{pbkdf2-sha256-600k}"));
        assertTrue(encoder.matches("Luna sobre el rio 42!", (String) saved.get("password_hash")));
        assertNotEquals("Luna sobre el rio 42!", saved.get("password_hash"));
        assertEquals("Paciente", jdbc.queryForObject("SELECT first_name FROM patients WHERE id = 1", String.class));
        assertNull(jdbc.queryForObject("SELECT birth_date FROM patients WHERE id = 1", LocalDate.class));
    }

    @Test
    void duplicateEmailRollsBackPatientInsertion() {
        service.register(request("ana@example.com"));
        assertThrows(RegistrationException.class, () -> service.register(request(" ANA@EXAMPLE.COM ")));
        assertEquals(2, jdbc.queryForObject("SELECT count(*) FROM patients", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
    }

    @Test
    void concurrentRegistrationsCreateOnlyOnePatientAndAccount() throws Exception {
        var ready = new CountDownLatch(2);
        var start = new CountDownLatch(1);
        try (var pool = Executors.newFixedThreadPool(2)) {
            Callable<Boolean> register = () -> {
                ready.countDown();
                assertTrue(start.await(10, TimeUnit.SECONDS));
                try { service.register(request("race@example.com")); return true; }
                catch (RegistrationException exception) {
                    assertEquals("EMAIL_ALREADY_EXISTS", exception.code()); return false;
                }
            };
            Future<Boolean> first = pool.submit(register);
            Future<Boolean> second = pool.submit(register);
            assertTrue(ready.await(10, TimeUnit.SECONDS)); start.countDown();
            assertNotEquals(first.get(20, TimeUnit.SECONDS), second.get(20, TimeUnit.SECONDS));
        }
        assertEquals(2, jdbc.queryForObject("SELECT count(*) FROM patients", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_accounts", Integer.class));
    }

    @Test
    void migrationPreservesExistingRecordsAndStartsAboveHighestPatientId() {
        String schema = "registration_migration_test";
        var old = Flyway.configure().dataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword())
                .schemas(schema).defaultSchema(schema).target("4").load();
        old.migrate();
        jdbc.update("INSERT INTO " + schema + ".patients (id, first_name, last_name) VALUES (99, 'Antes', 'Migración')");
        jdbc.update("INSERT INTO " + schema + ".menstrual_periods (patient_id, start_date, duration_days) VALUES (99, '2026-10-01', 5)");
        jdbc.update("INSERT INTO " + schema + ".symptoms (patient_id, symptom_date, symptom) VALUES (99, '2026-10-01', 'Fatiga')");
        Flyway.configure().dataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword())
                .schemas(schema).defaultSchema(schema).load().migrate();
        Long id = jdbc.queryForObject("INSERT INTO " + schema + ".patients (first_name, last_name, birth_date) VALUES ('Nueva', 'Paciente', '2000-01-01') RETURNING id", Long.class);
        assertEquals(100L, id);
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM " + schema + ".menstrual_periods WHERE patient_id = 99", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM " + schema + ".symptoms WHERE patient_id = 99", Integer.class));
    }
}
