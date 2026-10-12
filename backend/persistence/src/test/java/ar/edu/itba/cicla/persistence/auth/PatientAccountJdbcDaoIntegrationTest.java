package ar.edu.itba.cicla.persistence.auth;

import java.time.LocalDate;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

@Testcontainers
class PatientAccountJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    private PatientAccountJdbcDao dao;

    @BeforeEach
    void setup() {
        var dataSource = new DriverManagerDataSource(
                postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).load().migrate();
        dao = new PatientAccountJdbcDao(new JdbcTemplate(dataSource));
    }

    @Test
    void findsTheRequestedPatientsBirthDate() {
        var birthDate = LocalDate.of(2000, 2, 29);
        long patientId = dao.create("Ana", "Pérez", birthDate, "ana@example.com", "test-hash");
        dao.create("Eva", "López", LocalDate.of(1995, 6, 15), "eva@example.com", "test-hash");

        assertEquals(birthDate, dao.findBirthDateByPatientId(patientId).orElseThrow());
    }

    @Test
    void returnsEmptyForAnUnknownPatient() {
        assertTrue(dao.findBirthDateByPatientId(Long.MAX_VALUE).isEmpty());
    }

    @Test
    void returnsEmptyForTheLegacyPatientWithoutABirthDate() {
        assertTrue(dao.findBirthDateByPatientId(1L).isEmpty());
    }
}
