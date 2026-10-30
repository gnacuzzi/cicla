package ar.edu.itba.cicla.persistence.period;

import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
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
    void shrinkingAPeriodKeepsTheSymptomsOfTheDaysRemoved() {
        var period = dao.create(900, start, 5);
        dao.updateDates(900, period.id(), start.plusDays(2), 2);
        assertEquals(7, count(900));
        assertEquals(7, count(901));
        assertEquals(start.plusDays(3), dao.findById(900, period.id()).orElseThrow().endDate());
    }

    @Test
    void deletingAPeriodKeepsItsSymptomsAndCannotDeleteAnotherPatientsPeriod() {
        var period = dao.create(900, start, 5);
        assertFalse(dao.delete(901, period.id()));
        assertTrue(dao.findById(901, period.id()).isEmpty());
        assertTrue(dao.delete(900, period.id()));
        assertTrue(dao.findById(900, period.id()).isEmpty());
        assertEquals(7, count(900));
        assertEquals(7, count(901));
    }

    @Test
    void rollbackRestoresTheDeletedPeriod() {
        var period = dao.create(900, start, 5);
        assertThrows(IllegalStateException.class, () -> transaction.executeWithoutResult(status -> {
            dao.delete(900, period.id());
            throw new IllegalStateException("Simulated failure");
        }));
        assertTrue(dao.findById(900, period.id()).isPresent());
        assertEquals(7, count(900));
    }

    @Test
    void migrationFromV24PreservesLegacyPeriodsSymptomsAndRecentOrdering() {
        var source = jdbc.getDataSource(); // Exclusively this class's Testcontainers database.
        Flyway.configure().dataSource(source).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(source).target("24").load().migrate();
        for (int i = 0; i < 4; i++) dao.create(1, start.plusDays(i), 5);
        jdbc.update("INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (1, ?, 'Sintético')",
                java.sql.Date.valueOf(start));
        var before = dao.findByPatientId(1);
        var recent = dao.findRecentForHistory(1, MedicalHistoryQuery.all(), 3);

        Flyway.configure().dataSource(source).load().migrate();

        assertEquals(before, dao.findByPatientId(1));
        assertEquals(recent, dao.findRecentForHistory(1, MedicalHistoryQuery.all(), 3));
        assertEquals(before.subList(0, 3), recent);
        assertEquals(1, count(1));
        assertEquals(1, jdbc.queryForObject("""
                SELECT count(*) FROM pg_indexes
                WHERE schemaname = 'public' AND indexname = 'menstrual_periods_patient_start_idx'
                """, Integer.class));
    }

    private int count(long patient) {
        return jdbc.queryForObject("SELECT count(*) FROM symptoms WHERE patient_id = ?", Integer.class, patient);
    }
}
