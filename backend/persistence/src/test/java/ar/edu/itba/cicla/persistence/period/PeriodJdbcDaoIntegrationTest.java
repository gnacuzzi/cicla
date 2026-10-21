package ar.edu.itba.cicla.persistence.period;

import java.time.LocalDate;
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
class PeriodJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    private JdbcTemplate jdbc;
    private PeriodJdbcDao dao;
    private TransactionTemplate transaction;
    private final LocalDate start = LocalDate.of(2026, 12, 30);

    @BeforeEach
    void setup() {
        var source = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        Flyway.configure().dataSource(source).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(source).load().migrate();
        jdbc = new JdbcTemplate(source);
        dao = new PeriodJdbcDao(jdbc);
        transaction = new TransactionTemplate(new DataSourceTransactionManager(source));
        jdbc.update("INSERT INTO patients (id, first_name, last_name) VALUES (900, 'Ana', 'Pérez'), (901, 'Eva', 'López')");
        for (long patient : new long[]{900, 901}) {
            for (int day = -1; day <= 5; day++) {
                jdbc.update("INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (?, ?, 'Dolor')",
                        patient, java.sql.Date.valueOf(start.plusDays(day)));
            }
        }
    }

    @Test
    void shrinkingPreservesNewRangeSharedDatesAndOtherPatients() {
        var period = dao.create(900, start, 5);
        dao.create(900, start, 1);
        transaction.executeWithoutResult(status -> {
            dao.updateDates(900, period.id(), start.plusDays(2), 2);
            dao.deleteUncoveredSymptoms(900, start, start.plusDays(4));
        });
        assertEquals(5, count(900)); // two outside, two retained, one shared
        assertEquals(7, count(901));
        assertEquals(start.plusDays(3), dao.findById(900, period.id()).orElseThrow().endDate());
    }

    @Test
    void deletionPreservesSharedDatesAndCannotDeleteAnotherPatientsPeriod() {
        var period = dao.create(900, start, 5);
        dao.create(900, start.plusDays(4), 1);
        assertFalse(dao.delete(901, period.id()));
        assertTrue(dao.findById(901, period.id()).isEmpty());
        transaction.executeWithoutResult(status -> {
            assertTrue(dao.delete(900, period.id()));
            dao.deleteUncoveredSymptoms(900, start, start.plusDays(4));
        });
        assertEquals(3, count(900));
        assertEquals(7, count(901));
    }

    @Test
    void rollbackRestoresBothPeriodAndSymptomsAfterFailure() {
        var period = dao.create(900, start, 5);
        assertThrows(IllegalStateException.class, () -> transaction.executeWithoutResult(status -> {
            dao.delete(900, period.id());
            dao.deleteUncoveredSymptoms(900, start, start.plusDays(4));
            throw new IllegalStateException("Simulated failure");
        }));
        assertTrue(dao.findById(900, period.id()).isPresent());
        assertEquals(7, count(900));
    }

    private int count(long patient) {
        return jdbc.queryForObject("SELECT count(*) FROM symptoms WHERE patient_id = ?", Integer.class, patient);
    }
}
