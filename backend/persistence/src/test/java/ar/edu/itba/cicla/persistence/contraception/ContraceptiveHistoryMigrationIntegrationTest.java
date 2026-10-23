package ar.edu.itba.cicla.persistence.contraception;

import java.time.OffsetDateTime;
import java.util.List;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.support.TransactionTemplate;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;

@Testcontainers
class ContraceptiveHistoryMigrationIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    private DriverManagerDataSource source;
    private JdbcTemplate jdbc;
    private TransactionTemplate transaction;

    @BeforeEach
    void setup() {
        source = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        var flyway = Flyway.configure().dataSource(source).cleanDisabled(false).load();
        flyway.clean();
        flyway.migrate();
        jdbc = new JdbcTemplate(source);
        transaction = new TransactionTemplate(new DataSourceTransactionManager(source));
    }

    private long select(long patientId, String method, String custom) {
        return jdbc.queryForObject("""
                INSERT INTO patient_contraceptive_history (patient_id, method_code, method_name)
                VALUES (?, ?, ?) RETURNING id
                """, Long.class, patientId, method, custom);
    }

    @Test
    void seedsTheOrderedCatalogIncludingNoneAndOther() {
        assertEquals(List.of("Pastillas", "Anillo vaginal", "DIU", "Implante",
                "Inyectable", "Parche", "Sin método anticonceptivo", "Otro"), jdbc.queryForList(
                "SELECT display_name FROM contraceptive_methods WHERE active ORDER BY display_order", String.class));
        assertEquals(9, jdbc.queryForObject("SELECT count(*) FROM contraceptive_methods", Integer.class));
    }

    @Test
    void patientsStartUnspecifiedAndNoneIsAnExplicitSelection() {
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history", Integer.class));
        select(1L, "NONE", null);
        assertEquals("NONE", jdbc.queryForObject("""
                SELECT method_code FROM patient_contraceptive_history
                WHERE patient_id = 1 AND ended_at IS NULL
                """, String.class));
    }

    @Test
    void changingMethodRetainsThePreviousSelectionAndItsDates() {
        var first = OffsetDateTime.parse("2026-10-21T10:00:00-03:00");
        var changed = OffsetDateTime.parse("2026-10-22T12:00:00-03:00");
        jdbc.update("INSERT INTO patient_contraceptive_history (patient_id, method_code, selected_at) VALUES (1, 'PILL', ?)", first);
        transaction.executeWithoutResult(status -> {
            jdbc.update("UPDATE patient_contraceptive_history SET ended_at = ? WHERE patient_id = 1 AND ended_at IS NULL", changed);
            jdbc.update("INSERT INTO patient_contraceptive_history (patient_id, method_code, selected_at) VALUES (1, 'IUD', ?)", changed);
        });
        assertEquals(List.of("PILL", "IUD"), jdbc.queryForList(
                "SELECT method_code FROM patient_contraceptive_history WHERE patient_id = 1 ORDER BY selected_at, id", String.class));
        assertEquals(first.toInstant(), jdbc.queryForObject("SELECT selected_at FROM patient_contraceptive_history WHERE method_code = 'PILL'",
                OffsetDateTime.class).toInstant());
        assertEquals(changed.toInstant(), jdbc.queryForObject("SELECT ended_at FROM patient_contraceptive_history WHERE method_code = 'PILL'",
                OffsetDateTime.class).toInstant());
        assertEquals("IUD", jdbc.queryForObject("SELECT method_code FROM patient_contraceptive_history WHERE patient_id = 1 AND ended_at IS NULL", String.class));
    }

    @Test
    void onlyOneCurrentSelectionIsAllowedPerPatient() {
        select(1L, "PILL", null);
        assertThrows(DataIntegrityViolationException.class, () -> select(1L, "IUD", null));
        long other = jdbc.queryForObject("INSERT INTO patients (first_name, last_name) VALUES ('Eva', 'López') RETURNING id", Long.class);
        select(other, "IUD", null);
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history WHERE patient_id = 1 AND ended_at IS NULL", Integer.class));
        assertEquals("PILL", jdbc.queryForObject("SELECT method_code FROM patient_contraceptive_history WHERE patient_id = 1", String.class));
        assertEquals("IUD", jdbc.queryForObject("SELECT method_code FROM patient_contraceptive_history WHERE patient_id = ?", String.class, other));
    }

    @Test
    void rejectsUnknownPatientsMethodsAndInvalidDates() {
        assertThrows(DataIntegrityViolationException.class, () -> select(Long.MAX_VALUE, "PILL", null));
        assertThrows(DataIntegrityViolationException.class, () -> select(1L, "UNKNOWN", null));
        assertThrows(DataIntegrityViolationException.class, () -> select(1L, null, null));
        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update("""
                INSERT INTO patient_contraceptive_history (patient_id, method_code, selected_at, ended_at)
                VALUES (1, 'PILL', TIMESTAMPTZ '2026-10-22 12:00:00-03', TIMESTAMPTZ '2026-10-21 12:00:00-03')
                """));
        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update("""
                INSERT INTO patient_contraceptive_history (patient_id, method_code, selected_at)
                VALUES (1, 'PILL', NULL)
                """));
    }

    @Test
    void namesAreTrimmedAndOtherRequiresOneWhileNoneRejectsIt() {
        for (String value : new String[]{null, "", "   ", "\t\n", "  Personalizado  ", "\tPersonalizado", "x".repeat(101)}) {
            assertThrows(DataIntegrityViolationException.class, () -> select(1L, "OTHER", value));
        }
        assertThrows(DataIntegrityViolationException.class, () -> select(1L, "NONE", "Personalizado"));
        long id = select(1L, "OTHER", "Método personalizado");
        assertEquals("Método personalizado", jdbc.queryForObject(
                "SELECT method_name FROM patient_contraceptive_history WHERE id = ?", String.class, id));
    }

    @Test
    void failedReplacementRollsBackThePreviousCurrentSelection() {
        long previous = select(1L, "PILL", null);
        assertThrows(DataIntegrityViolationException.class, () -> transaction.executeWithoutResult(status -> {
            jdbc.update("UPDATE patient_contraceptive_history SET ended_at = CURRENT_TIMESTAMP WHERE id = ?", previous);
            select(1L, "UNKNOWN", null);
        }));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history", Integer.class));
        assertEquals(previous, jdbc.queryForObject("SELECT id FROM patient_contraceptive_history WHERE ended_at IS NULL", Long.class));
    }

    @Test
    void upgradingVersion16PreservesExistingPersonalRecordsAndDoesNotInventAMethod() {
        Flyway.configure().dataSource(source).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(source).target("16").load().migrate();
        jdbc.update("UPDATE patients SET birth_date = DATE '2000-03-15' WHERE id = 1");
        jdbc.update("INSERT INTO patient_accounts (patient_id, email, password_hash) VALUES (1, 'ana@example.com', 'test-hash')");
        long periodId = jdbc.queryForObject("""
                INSERT INTO menstrual_periods (patient_id, start_date, duration_days)
                VALUES (1, DATE '2026-10-01', 5) RETURNING id
                """, Long.class);
        long symptomId = jdbc.queryForObject("""
                INSERT INTO symptoms (patient_id, symptom_date, symptom)
                VALUES (1, DATE '2026-10-02', 'Cansancio') RETURNING id
                """, Long.class);
        Flyway.configure().dataSource(source).load().migrate();
        assertEquals("ana@example.com", jdbc.queryForObject("SELECT email FROM patient_accounts WHERE patient_id = 1", String.class));
        assertEquals("2000-03-15", jdbc.queryForObject("SELECT birth_date::text FROM patients WHERE id = 1", String.class));
        assertEquals(5, jdbc.queryForObject("SELECT duration_days FROM menstrual_periods WHERE id = ?", Integer.class, periodId));
        assertEquals("Cansancio", jdbc.queryForObject("SELECT symptom FROM symptoms WHERE id = ?", String.class, symptomId));
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history", Integer.class));
        assertEquals("21", Flyway.configure().dataSource(source).load().info().current().getVersion().toString());
    }
    @Test
    void knownMethodsAcceptAnOptionalNameAndInvalidNamesAreRejected() {
        for (String method : new String[]{"PILL", "IUD", "VAGINAL_RING", "IMPLANT", "INJECTION", "PATCH"}) {
            jdbc.update("DELETE FROM patient_contraceptive_history");
            long unnamed = select(1L, method, null);
            jdbc.update("UPDATE patient_contraceptive_history SET ended_at = CURRENT_TIMESTAMP WHERE id = ?", unnamed);
            long named = select(1L, method, "Nombre o variante");
            assertEquals("Nombre o variante", jdbc.queryForObject(
                    "SELECT method_name FROM patient_contraceptive_history WHERE id = ?", String.class, named));
            jdbc.update("DELETE FROM patient_contraceptive_history");
            for (String invalid : new String[]{"", "   ", "\t\n", " Nombre ", "x".repeat(101)}) {
                assertThrows(DataIntegrityViolationException.class, () -> select(1L, method, invalid));
            }
        }
    }

    @Test
    void switchingBetweenNamesOfTheSameMethodPreservesBothEntries() {
        long first = select(1L, "PILL", "Nombre A");
        transaction.executeWithoutResult(status -> {
            jdbc.update("UPDATE patient_contraceptive_history SET ended_at = CURRENT_TIMESTAMP WHERE id = ?", first);
            select(1L, "PILL", "Nombre B");
        });
        assertEquals(List.of("Nombre A", "Nombre B"), jdbc.queryForList(
                "SELECT method_name FROM patient_contraceptive_history WHERE patient_id = 1 ORDER BY selected_at, id", String.class));
        assertEquals("Nombre B", jdbc.queryForObject("SELECT method_name FROM patient_contraceptive_history WHERE patient_id = 1 AND ended_at IS NULL", String.class));
        assertEquals(2, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history WHERE patient_id = 1 AND method_code = 'PILL'", Integer.class));
    }

    @Test
    void upgradingVersion17PreservesNamesAndHistoryForRetiredCatalogOptions() {
        Flyway.configure().dataSource(source).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(source).target("17").load().migrate();
        jdbc.update("""
                INSERT INTO patient_contraceptive_history
                    (patient_id, method_code, custom_method, selected_at, ended_at)
                VALUES (1, 'OTHER', 'Nombre guardado', TIMESTAMPTZ '2026-10-21 10:00:00-03', TIMESTAMPTZ '2026-10-22 10:00:00-03')
                """);
        jdbc.update("INSERT INTO patient_contraceptive_history (patient_id, method_code) VALUES (1, 'CONDOM')");
        Flyway.configure().dataSource(source).load().migrate();
        assertEquals("Nombre guardado", jdbc.queryForObject(
                "SELECT method_name FROM patient_contraceptive_history WHERE method_code = 'OTHER'", String.class));
        assertEquals("CONDOM", jdbc.queryForObject(
                "SELECT method_code FROM patient_contraceptive_history WHERE patient_id = 1 AND ended_at IS NULL", String.class));
        assertFalse(jdbc.queryForObject("SELECT active FROM contraceptive_methods WHERE code = 'CONDOM'", Boolean.class));
        assertEquals(2, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history", Integer.class));
    }
}
