package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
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
    void loadsGenericAmbiguityRulesAndAdditionalSafeAliases() {
        BiomarkerAssociation expected = BiomarkerAssociation.ambiguous(
                AssociationReason.INSUFFICIENT_SPECIFICITY, List.of("FREE_T4_SERUM_PLASMA"));

        assertEquals(expected,
                catalog.findAmbiguousAssociationByNormalizedAlias("T4").orElseThrow());
        assertEquals(expected,
                catalog.findAmbiguousAssociationByNormalizedAlias("TIROXINA").orElseThrow());
        assertTrue(catalog.findAmbiguousAssociationByNormalizedAlias("T4 LIBRE").isEmpty());
        assertEquals(List.of("TOTAL_CHOLESTEROL_SERUM_PLASMA"),
                catalog.findActiveByNormalizedAlias("COLESTEROL").stream()
                        .map(biomarker -> biomarker.code()).toList());
        assertEquals(List.of("HDL_CHOLESTEROL_SERUM_PLASMA"),
                catalog.findActiveByNormalizedAlias("HDL").stream()
                        .map(biomarker -> biomarker.code()).toList());
        assertEquals(List.of("LDL_CHOLESTEROL_SERUM_PLASMA"),
                catalog.findActiveByNormalizedAlias("LDL").stream()
                        .map(biomarker -> biomarker.code()).toList());
        assertEquals(List.of("EN ORINA", "URINARIA", "URINARIO", "ORINA"),
                catalog.findIncompatibleContextMarkers());
        assertTrue(catalog.findAllActive().stream().allMatch(biomarker -> !biomarker.aliases().isEmpty()));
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
    void replacesTheCompleteAssociationDecisionAndItsCandidates() {
        var analysis = analyses.createPending(1L, analysis());
        long resultId = analysis.results().getFirst().id();
        BiomarkerAssociation ambiguous = BiomarkerAssociation.ambiguous(
                AssociationReason.MULTIPLE_CATALOG_MATCHES,
                List.of("GLUCOSE_SERUM_PLASMA", "CREATININE_SERUM_PLASMA"));

        assertTrue(catalog.updateResultAssociation(1L, resultId, ambiguous));
        assertEquals(new BiomarkerAssociation(AssociationStatus.AMBIGUOUS,
                        AssociationReason.MULTIPLE_CATALOG_MATCHES, null,
                        List.of("CREATININE_SERUM_PLASMA", "GLUCOSE_SERUM_PLASMA")),
                catalog.findResultAssociation(1L, resultId).orElseThrow());
        assertEquals(AssociationStatus.AMBIGUOUS,
                analyses.findById(1L, analysis.id()).orElseThrow().results().getFirst()
                        .association().status());

        BiomarkerAssociation matched = BiomarkerAssociation.matched(
                AssociationReason.EXACT_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA");
        assertTrue(catalog.updateResultAssociation(1L, resultId, matched));
        assertEquals(matched, catalog.findResultAssociation(1L, resultId).orElseThrow());
        assertEquals(0, jdbc.queryForObject("""
                SELECT count(*) FROM blood_analysis_result_biomarker_candidates WHERE result_id = ?
                """, Integer.class, resultId));
    }

    @Test
    void newResultsStartAsUnmatchedWithoutCandidates() {
        var analysis = analyses.createPending(1L, analysis());

        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH),
                analysis.results().getFirst().association());
    }

    @Test
    void doesNotAssignAnotherPatientsResult() {
        var analysis = analyses.createPending(1L, analysis());
        long resultId = analysis.results().getFirst().id();
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        long otherPatientId = jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);

        assertFalse(catalog.updateResultBiomarker(otherPatientId, resultId, "GLUCOSE_SERUM_PLASMA"));
        assertFalse(catalog.updateResultAssociation(otherPatientId, resultId,
                BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_UNIT)));
        assertTrue(catalog.findResultAssociation(otherPatientId, resultId).isEmpty());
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

    @Test
    void migratesExistingBiomarkerCodesToMatchedAssociations() {
        var dataSource = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(),
                postgres.getPassword());
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).target("13").load().migrate();
        JdbcTemplate version13 = new JdbcTemplate(dataSource);
        byte[] pdf = "%PDF legacy".getBytes(StandardCharsets.UTF_8);
        long resultId = version13.queryForObject("""
                WITH document AS (
                    INSERT INTO analysis_documents
                        (patient_id, original_file_name, content_type, size_bytes, sha256, content)
                    VALUES (1, 'legacy.pdf', 'application/pdf', ?, ?, ?)
                    RETURNING id
                ), analysis AS (
                    INSERT INTO blood_analyses
                        (patient_id, document_id, status, extraction_status, analysis_date,
                         confirmed_at, idempotency_key)
                    SELECT 1, id, 'CONFIRMED', 'COMPLETED', DATE '2026-10-01', CURRENT_TIMESTAMP, ?
                    FROM document
                    RETURNING id
                )
                INSERT INTO blood_analysis_results
                    (analysis_id, position, original_name, value_text, value_type, classification,
                     biomarker_code)
                SELECT id, 0, 'Glucemia', '92', 'NUMERIC', 'UNCLASSIFIED',
                       'GLUCOSE_SERUM_PLASMA'
                FROM analysis
                RETURNING id
                """, Long.class, pdf.length, "0".repeat(64), pdf, UUID.randomUUID());

        Flyway.configure().dataSource(dataSource).load().migrate();

        assertEquals("MATCHED", version13.queryForObject(
                "SELECT association_status FROM blood_analysis_results WHERE id = ?",
                String.class, resultId));
        assertEquals("NORMALIZED_ALIAS_AND_UNIT", version13.queryForObject(
                "SELECT association_reason FROM blood_analysis_results WHERE id = ?",
                String.class, resultId));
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
