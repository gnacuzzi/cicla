package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;

@Testcontainers
class BiomarkerCatalogJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    private JdbcTemplate jdbc;
    private BiomarkerCatalogJdbcDao catalog;
    private BloodAnalysisJdbcDao analyses;

    @BeforeEach
    void setup() {
        var dataSource = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(),
                postgres.getPassword());
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).load().migrate();
        jdbc = new JdbcTemplate(dataSource);
        catalog = new BiomarkerCatalogJdbcDao(jdbc);
        analyses = new BloodAnalysisJdbcDao(jdbc);
    }

    @Test
    void loadsTheTenActiveBiomarkersWithTheirLoincMetadata() {
        var biomarkers = catalog.findAllActive();

        assertEquals(10, biomarkers.size());
        var glucose = catalog.findByCode("GLUCOSE_SERUM_PLASMA").orElseThrow();
        assertEquals("Glucosa", glucose.displayName());
        assertEquals("http://loinc.org", glucose.terminologySystem());
        assertEquals("2345-7", glucose.loincCode());
        assertEquals("2.83", glucose.loincVersion());
        assertEquals("Ser/Plas", glucose.system());
        assertNull(glucose.method());
        assertTrue(glucose.active());
    }

    @Test
    void loadsControlledAliasesAndUnitNormalizations() {
        var glucose = catalog.findByCode("GLUCOSE_SERUM_PLASMA").orElseThrow();
        var tsh = catalog.findByCode("TSH_SERUM_PLASMA").orElseThrow();

        assertEquals(List.of("Glucemia", "Glucosa", "Glucosa en sangre"), glucose.aliases());
        assertTrue(glucose.units().stream().anyMatch(unit -> unit.alias().equals("mg/dl")
                && unit.normalizedUnit().equals("mg/dL") && unit.unitKey().equals("mg/dL")));
        assertTrue(tsh.units().stream().anyMatch(unit -> unit.alias().equals("µUI/mL")
                && unit.normalizedUnit().equals("m[IU]/L") && unit.unitKey().equals("m[IU]/L")));
    }

    @Test
    void findsOnlyConfiguredBiomarkersByNormalizedAlias() {
        assertEquals(List.of("GLUCOSE_SERUM_PLASMA"),
                catalog.findActiveByNormalizedAlias("GLUCOSA EN SANGRE").stream()
                        .map(biomarker -> biomarker.code()).toList());
        assertTrue(catalog.findActiveByNormalizedAlias("T4").isEmpty());
        assertTrue(catalog.findActiveByNormalizedAlias("GLUCOSA_DESCONOCIDA").isEmpty());
    }

    @Test
    void assignsAndClearsABiomarkerWithoutReplacingOriginalResultData() {
        var analysis = analyses.createPending(1L, analysis());
        long resultId = analysis.results().getFirst().id();

        assertTrue(catalog.updateResultBiomarker(1L, resultId, "GLUCOSE_SERUM_PLASMA"));
        assertEquals("GLUCOSE_SERUM_PLASMA",
                catalog.findResultBiomarkerCode(1L, resultId).orElseThrow());

        var stored = analyses.findById(1L, analysis.id()).orElseThrow().results().getFirst();
        assertEquals("GLUCOSE_SERUM_PLASMA", stored.biomarkerCode());
        assertEquals("Glucemia", stored.originalName());
        assertEquals("92,5", stored.value());
        assertEquals("mg/dl", stored.unit());
        assertEquals(new ReferenceRange("70", "100", "70 - 100 mg/dl"), stored.referenceRange());

        assertTrue(catalog.updateResultBiomarker(1L, resultId, null));
        assertTrue(catalog.findResultBiomarkerCode(1L, resultId).isEmpty());
        assertNull(analyses.findById(1L, analysis.id()).orElseThrow()
                .results().getFirst().biomarkerCode());
    }

    @Test
    void doesNotAssignAnotherPatientsResult() {
        var analysis = analyses.createPending(1L, analysis());
        long resultId = analysis.results().getFirst().id();
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        long otherPatientId = jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);

        assertFalse(catalog.updateResultBiomarker(otherPatientId, resultId, "GLUCOSE_SERUM_PLASMA"));
        assertTrue(catalog.findResultBiomarkerCode(otherPatientId, resultId).isEmpty());
        assertTrue(catalog.findResultBiomarkerCode(1L, resultId).isEmpty());
    }

    @Test
    void rejectsAnUnknownBiomarkerCode() {
        var analysis = analyses.createPending(1L, analysis());
        long resultId = analysis.results().getFirst().id();

        assertThrows(DataIntegrityViolationException.class,
                () -> catalog.updateResultBiomarker(1L, resultId, "UNKNOWN"));
        assertTrue(catalog.findResultBiomarkerCode(1L, resultId).isEmpty());
    }

    private static NewBloodAnalysis analysis() {
        byte[] pdf = "%PDF catalog".getBytes(StandardCharsets.UTF_8);
        return new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("glucemia.pdf", "application/pdf", pdf),
                LocalDate.of(2026, 10, 17), ExtractionStatus.COMPLETED,
                List.of(new NewAnalysisResult(0, "Glucemia", "92,5", AnalysisValueType.NUMERIC,
                        "mg/dl", new ReferenceRange("70", "100", "70 - 100 mg/dl"),
                        ResultClassification.WITHIN_RANGE)));
    }
}
