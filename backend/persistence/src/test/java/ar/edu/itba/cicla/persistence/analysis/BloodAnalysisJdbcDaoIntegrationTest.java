package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.ConfirmedAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;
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
class BloodAnalysisJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    private JdbcTemplate jdbc;
    private BloodAnalysisJdbcDao dao;
    private TransactionTemplate transaction;

    @BeforeEach
    void setup() {
        var dataSource = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).load().migrate();
        jdbc = new JdbcTemplate(dataSource);
        dao = new BloodAnalysisJdbcDao(jdbc);
        transaction = new TransactionTemplate(new DataSourceTransactionManager(dataSource));
    }

    @Test
    void createsPendingAnalysisWithImmutableDocumentAndAssociatedResults() {
        byte[] pdf = "%PDF-1.7 test".getBytes(StandardCharsets.UTF_8);
        var request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("laboratorio.pdf", "application/pdf", pdf),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED,
                List.of(
                        new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL",
                                new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                                ResultClassification.WITHIN_RANGE),
                        new NewAnalysisResult(1, "Anticuerpos", "Negativo", AnalysisValueType.QUALITATIVE,
                                null, new ReferenceRange(null, null, "Negativo"),
                                ResultClassification.UNCLASSIFIED)));

        var created = dao.createPending(1L, request);

        assertTrue(created.id() > 0);
        assertEquals(1L, created.patientId());
        assertEquals("PENDING_REVIEW", created.status().name());
        assertEquals(created.document().id(),
                jdbc.queryForObject("SELECT document_id FROM blood_analyses WHERE id = ?", Long.class, created.id()));
        assertEquals(2, created.results().size());
        assertEquals("Negativo", created.results().get(1).value());
        assertNull(created.results().get(1).unit());

        var storedDocument = dao.findDocumentByAnalysisId(1L, created.id()).orElseThrow();
        assertArrayEquals(pdf, storedDocument.content());
        assertEquals(pdf.length, storedDocument.metadata().sizeBytes());

        pdf[0] = 'X';
        assertEquals('%', storedDocument.content()[0]);
    }

    @Test
    void keepsIncompleteExtractionFieldsNullForReview() {
        var request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("parcial.pdf", "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.PARTIAL,
                List.of(new NewAnalysisResult(0, "TSH", "2.1", AnalysisValueType.NUMERIC,
                        null, null, ResultClassification.UNCLASSIFIED)));

        var created = dao.createPending(1L, request);

        assertNull(created.analysisDate());
        assertNull(created.results().getFirst().unit());
        assertNull(created.results().getFirst().referenceRange());
    }

    @Test
    void preservesReferenceRangeInclusivity() {
        ReferenceRange strictUpperBound = new ReferenceRange(null, "10", "< 10", null, false);
        var request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("limite.pdf", "application/pdf",
                        "%PDF".getBytes(StandardCharsets.UTF_8)),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED,
                List.of(new NewAnalysisResult(0, "Resultado", "10", AnalysisValueType.NUMERIC, "mg/dL",
                        strictUpperBound, ResultClassification.ABOVE_RANGE,
                        ClassificationReason.VALUE_ABOVE_MAXIMUM)));

        var created = dao.createPending(1L, request);

        assertEquals(strictUpperBound, created.results().getFirst().referenceRange());
        assertFalse(jdbc.queryForObject("""
                SELECT reference_maximum_inclusive
                FROM blood_analysis_results
                WHERE id = ?
                """, Boolean.class, created.results().getFirst().id()));
    }

    @Test
    void storesAmbiguousReferenceRangeAsUnclassifiedWithItsReason() {
        var request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("hormonas.pdf", "application/pdf",
                        "%PDF".getBytes(StandardCharsets.UTF_8)),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED,
                List.of(new NewAnalysisResult(0, "Estradiol", "78", AnalysisValueType.NUMERIC, "pg/mL",
                        new ReferenceRange(null, null,
                                "Fase folicular: 20-140; fase lutea: 35-250 pg/mL"),
                        ResultClassification.UNCLASSIFIED,
                        ClassificationReason.AMBIGUOUS_REFERENCE_RANGE)));

        var created = dao.createPending(1L, request);

        assertEquals(ResultClassification.UNCLASSIFIED, created.results().getFirst().classification());
        assertEquals(ClassificationReason.AMBIGUOUS_REFERENCE_RANGE,
                created.results().getFirst().classificationReason());
        assertEquals("AMBIGUOUS_REFERENCE_RANGE", jdbc.queryForObject("""
                SELECT classification_reason
                FROM blood_analysis_results
                WHERE id = ?
                """, String.class, created.results().getFirst().id()));
    }

    @Test
    void databaseRejectsAClassificationWithAnInconsistentReason() {
        var created = dao.createPending(1L, analysis("clasificacion.pdf", LocalDate.of(2026, 10, 10)));

        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update("""
                UPDATE blood_analysis_results
                SET classification = 'WITHIN_RANGE', classification_reason = 'AMBIGUOUS_REFERENCE_RANGE'
                WHERE analysis_id = ?
                """, created.id()));
    }

    // La restricción de la tabla tiene que admitir todos los tipos del contrato, incluido NUMERIC_BOUND.
    @Test
    void storesEveryValueType() {
        AnalysisValueType[] types = AnalysisValueType.values();
        List<NewAnalysisResult> results = IntStream.range(0, types.length)
                .mapToObj(position -> new NewAnalysisResult(position, "Resultado " + position, "< 5",
                        types[position], null, null, ResultClassification.UNCLASSIFIED))
                .toList();
        var request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("tipos.pdf", "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.PARTIAL, results);

        var created = dao.createPending(1L, request);

        assertEquals(List.of(types), created.results().stream().map(AnalysisResult::valueType).toList());
    }

    @Test
    void storesExtractionIssuesWithThePendingAnalysis() {
        var issues = List.of(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_NOT_EXTRACTED),
                ExtractionIssue.forResult(0, ExtractionIssueCode.UNIT_NOT_EXTRACTED),
                ExtractionIssue.forResult(1, ExtractionIssueCode.RANGE_NOT_EXTRACTED));

        var created = dao.createPending(1L, analysisWithIssues(issues));

        assertEquals(issues, created.extractionIssues());
        assertEquals(issues, dao.findById(1L, created.id()).orElseThrow().extractionIssues());
    }

    @Test
    void rejectsAnIssueForAResultThatDoesNotExist() {
        var issues = List.of(ExtractionIssue.forResult(5, ExtractionIssueCode.UNIT_NOT_EXTRACTED));

        assertThrows(DataIntegrityViolationException.class, () -> dao.createPending(1L, analysisWithIssues(issues)));
    }

    @Test
    void editingTheDraftStoresOnlyItsRemainingExtractionIssues() {
        var created = dao.createPending(1L, analysisWithIssues(List.of(
                ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_NOT_EXTRACTED),
                ExtractionIssue.forResult(1, ExtractionIssueCode.UNIT_NOT_EXTRACTED))));
        var remaining = List.of(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_NOT_EXTRACTED));

        var updated = dao.updatePending(1L, created.id(), created.version(), null, List.of(
                new NewAnalysisResult(0, "Hemoglobina", "13,2", AnalysisValueType.NUMERIC, null, null,
                        ResultClassification.UNCLASSIFIED)), remaining).orElseThrow();

        assertEquals(remaining, updated.extractionIssues());
    }

    @Test
    void confirmingRemovesTheExtractionIssues() {
        var created = dao.createPending(1L, analysisWithIssues(List.of(
                ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_REVIEW_REQUIRED),
                ExtractionIssue.forResult(0, ExtractionIssueCode.RANGE_NOT_EXTRACTED))));

        var confirmed = dao.confirmPending(1L, created.id(), created.version(), LocalDate.of(2026, 3, 15), List.of(
                new NewAnalysisResult(0, "Glucemia", "91", AnalysisValueType.NUMERIC, "mg/dl", null,
                        ResultClassification.UNCLASSIFIED))).orElseThrow();

        assertTrue(confirmed.extractionIssues().isEmpty());
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM blood_analysis_extraction_issues WHERE analysis_id = ?", Integer.class,
                created.id()));
    }

    private static NewBloodAnalysis analysisWithIssues(List<ExtractionIssue> issues) {
        return new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("advertencias.pdf", "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.PARTIAL, List.of(
                new NewAnalysisResult(0, "Glucemia", "91", AnalysisValueType.NUMERIC, null, null,
                        ResultClassification.UNCLASSIFIED),
                new NewAnalysisResult(1, "Uremia", "29", AnalysisValueType.NUMERIC, "mg/dl", null,
                        ResultClassification.UNCLASSIFIED)), issues);
    }

    @Test
    void neverLoadsAnotherPatientsAnalysisOrDocument() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        long otherPatient = jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);
        var request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("privado.pdf", "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.FAILED, List.of());
        var created = dao.createPending(1L, request);

        assertTrue(dao.findById(otherPatient, created.id()).isEmpty());
        assertTrue(dao.findDocumentByAnalysisId(otherPatient, created.id()).isEmpty());
    }

    @Test
    void replacesPendingDraftWithoutChangingOriginalDocument() {
        byte[] pdf = "%PDF original".getBytes(StandardCharsets.UTF_8);
        var created = dao.createPending(1L, new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("original.pdf", "application/pdf", pdf),
                null, ExtractionStatus.PARTIAL,
                List.of(new NewAnalysisResult(0, "Glucosa", null, AnalysisValueType.UNKNOWN,
                        null, null, ResultClassification.UNCLASSIFIED))));

        var updated = dao.updatePending(1L, created.id(), created.version(), LocalDate.of(2026, 10, 11), List.of(
                new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL",
                        new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                        ResultClassification.WITHIN_RANGE),
                new NewAnalysisResult(1, "Hemoglobina", "13.2", AnalysisValueType.NUMERIC, "g/dL",
                        new ReferenceRange("12", "16", "12 - 16 g/dL"),
                        ResultClassification.WITHIN_RANGE)), List.of()).orElseThrow();

        assertEquals(LocalDate.of(2026, 10, 11), updated.analysisDate());
        assertEquals(created.version() + 1, updated.version());
        assertEquals(2, updated.results().size());
        assertEquals("92", updated.results().getFirst().value());
        assertEquals("Hemoglobina", updated.results().get(1).originalName());
        assertEquals(created.document().id(), updated.document().id());
        assertArrayEquals(pdf, dao.findDocumentByAnalysisId(1L, created.id()).orElseThrow().content());
    }

    @Test
    void rejectsASecondDraftUpdateUsingTheSameVersion() {
        var created = dao.createPending(1L, analysis("versionado.pdf", LocalDate.of(2026, 10, 10)));

        var firstUpdate = dao.updatePending(
                1L, created.id(), created.version(), LocalDate.of(2026, 10, 11), List.of(), List.of())
                .orElseThrow();
        var staleUpdate = dao.updatePending(
                1L, created.id(), created.version(), LocalDate.of(2026, 10, 12), List.of(), List.of());

        assertTrue(staleUpdate.isEmpty());
        assertEquals(created.version() + 1, firstUpdate.version());
        var persisted = dao.findById(1L, created.id()).orElseThrow();
        assertEquals(LocalDate.of(2026, 10, 11), persisted.analysisDate());
        assertEquals(firstUpdate.version(), persisted.version());
    }

    @Test
    void doesNotUpdateDraftOwnedByAnotherPatient() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        long otherPatient = jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);
        var created = dao.createPending(1L, new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("privado.pdf", "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.FAILED, List.of()));

        var result = dao.updatePending(
                otherPatient, created.id(), created.version(), LocalDate.of(2026, 10, 11), List.of(), List.of());

        assertTrue(result.isEmpty());
        assertNull(dao.findById(1L, created.id()).orElseThrow().analysisDate());
    }

    @Test
    void doesNotModifyConfirmedAnalysis() {
        var created = dao.createPending(1L, new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("confirmado.pdf", "application/pdf",
                        "%PDF".getBytes(StandardCharsets.UTF_8)),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED,
                List.of(new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC,
                        "mg/dL", null, ResultClassification.UNCLASSIFIED))));
        jdbc.update("""
                UPDATE blood_analyses
                SET status = 'CONFIRMED', confirmed_at = CURRENT_TIMESTAMP
                WHERE id = ?
                """, created.id());

        var result = dao.updatePending(
                1L, created.id(), created.version(), LocalDate.of(2026, 10, 11), List.of(), List.of());

        assertTrue(result.isEmpty());
        var unchanged = dao.findById(1L, created.id()).orElseThrow();
        assertEquals(LocalDate.of(2026, 10, 10), unchanged.analysisDate());
        assertEquals(1, unchanged.results().size());
    }

    @Test
    void confirmsPendingAnalysisWithFinalResultsAndOriginalDocument() {
        byte[] pdf = "%PDF original".getBytes(StandardCharsets.UTF_8);
        var created = dao.createPending(1L, new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("original.pdf", "application/pdf", pdf),
                null, ExtractionStatus.PARTIAL,
                List.of(new NewAnalysisResult(0, "Glucosa", null, AnalysisValueType.UNKNOWN,
                        null, null, ResultClassification.UNCLASSIFIED))));
        var finalResults = List.of(
                new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL",
                        new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                        ResultClassification.WITHIN_RANGE),
                new NewAnalysisResult(1, "Anticuerpos", "Negativo", AnalysisValueType.QUALITATIVE,
                        null, new ReferenceRange(null, null, "Negativo"),
                        ResultClassification.UNCLASSIFIED));

        var confirmed = dao.confirmPending(
                1L, created.id(), created.version(), LocalDate.of(2026, 10, 12), finalResults)
                .orElseThrow();

        assertEquals("CONFIRMED", confirmed.status().name());
        assertEquals(created.version() + 1, confirmed.version());
        assertEquals(LocalDate.of(2026, 10, 12), confirmed.analysisDate());
        assertNotNull(confirmed.confirmedAt());
        assertEquals(2, confirmed.results().size());
        assertEquals("92", confirmed.results().getFirst().value());
        assertEquals("Negativo", confirmed.results().get(1).value());
        assertEquals(created.document().id(), confirmed.document().id());
        assertArrayEquals(pdf, dao.findDocumentByAnalysisId(1L, created.id()).orElseThrow().content());
    }

    @Test
    void doesNotConfirmAnalysisOwnedByAnotherPatient() {
        long otherPatient = insertPatient();
        var created = dao.createPending(1L, analysis("privado.pdf", LocalDate.of(2026, 10, 10)));

        var result = dao.confirmPending(
                otherPatient, created.id(), created.version(), LocalDate.of(2026, 10, 12), List.of());

        assertTrue(result.isEmpty());
        var unchanged = dao.findById(1L, created.id()).orElseThrow();
        assertEquals("PENDING_REVIEW", unchanged.status().name());
        assertNull(unchanged.confirmedAt());
        assertEquals(1, unchanged.results().size());
    }

    @Test
    void doesNotConfirmAnalysisThatIsAlreadyConfirmed() {
        var created = dao.createPending(1L, analysis("confirmado.pdf", LocalDate.of(2026, 10, 10)));
        confirm(created.id());

        var result = dao.confirmPending(
                1L, created.id(), created.version(), LocalDate.of(2026, 10, 12), List.of());

        assertTrue(result.isEmpty());
        var unchanged = dao.findById(1L, created.id()).orElseThrow();
        assertEquals(LocalDate.of(2026, 10, 10), unchanged.analysisDate());
        assertEquals(1, unchanged.results().size());
    }

    @Test
    void rollsBackConfirmationWhenReplacingResultsFails() {
        var created = dao.createPending(1L, analysis("rollback.pdf", LocalDate.of(2026, 10, 10)));
        var duplicatedPositions = List.of(
                new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL",
                        null, ResultClassification.UNCLASSIFIED),
                new NewAnalysisResult(0, "Hemoglobina", "13.2", AnalysisValueType.NUMERIC, "g/dL",
                        null, ResultClassification.UNCLASSIFIED));

        assertThrows(DataIntegrityViolationException.class, () -> transaction.executeWithoutResult(status ->
                dao.confirmPending(
                        1L, created.id(), created.version(), LocalDate.of(2026, 10, 12), duplicatedPositions)));

        var unchanged = dao.findById(1L, created.id()).orElseThrow();
        assertEquals("PENDING_REVIEW", unchanged.status().name());
        assertNull(unchanged.confirmedAt());
        assertEquals(LocalDate.of(2026, 10, 10), unchanged.analysisDate());
        assertEquals(1, unchanged.results().size());
        assertEquals("Glucosa", unchanged.results().getFirst().originalName());
    }

    @Test
    void updatesConfirmedAnalysisPreservingRetainedResultAndDocumentIds() {
        byte[] pdf = "%PDF original".getBytes(StandardCharsets.UTF_8);
        var created = dao.createPending(1L, new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("original.pdf", "application/pdf", pdf),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED, List.of(
                new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL",
                        new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                        ResultClassification.WITHIN_RANGE),
                new NewAnalysisResult(1, "Hemoglobina", "13", AnalysisValueType.NUMERIC, "g/dL",
                        new ReferenceRange("12", "16", "12 - 16 g/dL"),
                        ResultClassification.WITHIN_RANGE))));
        confirm(created.id());
        var confirmed = dao.findById(1L, created.id()).orElseThrow();
        long removedId = confirmed.results().getFirst().id();
        long retainedId = confirmed.results().get(1).id();
        Instant confirmedAt = confirmed.confirmedAt();
        jdbc.update("""
                UPDATE blood_analysis_results
                SET biomarker_code = NULL, association_status = 'AMBIGUOUS',
                    association_reason = 'INSUFFICIENT_SPECIFICITY'
                WHERE id = ?
                """, retainedId);
        jdbc.update("""
                INSERT INTO blood_analysis_result_biomarker_candidates (result_id, biomarker_code)
                VALUES (?, 'HEMOGLOBIN_BLOOD')
                """, retainedId);

        var updated = dao.updateConfirmed(1L, created.id(), confirmed.version(), LocalDate.of(2026, 10, 12), List.of(
                new ConfirmedAnalysisResultUpdate(retainedId,
                        new NewAnalysisResult(0, "Hemoglobina", "13,4", AnalysisValueType.NUMERIC, "g/dl",
                                new ReferenceRange("12", "16", "12 - 16 g/dl"),
                                ResultClassification.WITHIN_RANGE)),
                new ConfirmedAnalysisResultUpdate(null,
                        new NewAnalysisResult(1, "TSH", "2,1", AnalysisValueType.NUMERIC, "mUI/L",
                                new ReferenceRange("0,4", "4,0", "0,4 - 4,0 mUI/L"),
                                ResultClassification.WITHIN_RANGE)))).orElseThrow();

        assertEquals(LocalDate.of(2026, 10, 12), updated.analysisDate());
        assertEquals(confirmedAt, updated.confirmedAt());
        assertEquals(List.of(retainedId), updated.results().stream().limit(1).map(AnalysisResult::id).toList());
        assertEquals("13,4", updated.results().getFirst().value());
        assertEquals("TSH", updated.results().get(1).originalName());
        assertNotEquals(retainedId, updated.results().get(1).id());
        assertEquals("UNMATCHED", updated.results().getFirst().association().status().name());
        assertEquals("NO_CATALOG_MATCH", updated.results().getFirst().association().reason().name());
        assertTrue(updated.results().getFirst().association().candidateCodes().isEmpty());
        assertEquals(0, jdbc.queryForObject("""
                SELECT COUNT(*)
                FROM blood_analysis_result_biomarker_candidates
                WHERE result_id = ?
                """, Integer.class, retainedId));
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM blood_analysis_results WHERE id = ?", Integer.class, removedId));
        assertEquals(created.document().id(), updated.document().id());
        assertArrayEquals(pdf, dao.findDocumentByAnalysisId(1L, created.id()).orElseThrow().content());
    }

    @Test
    void reordersRetainedResultsWithoutChangingTheirIds() {
        var created = dao.createPending(1L, new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("orden.pdf", "application/pdf",
                        "%PDF".getBytes(StandardCharsets.UTF_8)),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED, List.of(
                new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL", null,
                        ResultClassification.UNCLASSIFIED),
                new NewAnalysisResult(1, "TSH", "2,1", AnalysisValueType.NUMERIC, "mUI/L", null,
                        ResultClassification.UNCLASSIFIED))));
        confirm(created.id());
        var before = dao.findById(1L, created.id()).orElseThrow();
        long glucoseId = before.results().getFirst().id();
        long tshId = before.results().get(1).id();

        var updated = dao.updateConfirmed(1L, created.id(), before.version(), before.analysisDate(), List.of(
                new ConfirmedAnalysisResultUpdate(glucoseId,
                        new NewAnalysisResult(1, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL", null,
                                ResultClassification.UNCLASSIFIED)),
                new ConfirmedAnalysisResultUpdate(tshId,
                        new NewAnalysisResult(0, "TSH", "2,1", AnalysisValueType.NUMERIC, "mUI/L", null,
                                ResultClassification.UNCLASSIFIED)))).orElseThrow();

        assertEquals(List.of(tshId, glucoseId), updated.results().stream().map(AnalysisResult::id).toList());
        assertEquals(List.of(0, 1), updated.results().stream().map(AnalysisResult::position).toList());
    }

    @Test
    void doesNotUpdateConfirmedAnalysisOwnedByAnotherPatientOrAPendingAnalysis() {
        long otherPatient = insertPatient();
        var pending = dao.createPending(1L, analysis("pendiente.pdf", LocalDate.of(2026, 10, 10)));
        var confirmed = dao.createPending(1L, analysis("confirmado.pdf", LocalDate.of(2026, 10, 10)));
        confirm(confirmed.id());

        assertTrue(dao.updateConfirmed(
                otherPatient, confirmed.id(), confirmed.version(), LocalDate.of(2026, 10, 12), List.of())
                .isEmpty());
        assertTrue(dao.updateConfirmed(
                1L, pending.id(), pending.version(), LocalDate.of(2026, 10, 12), List.of()).isEmpty());
        assertEquals(LocalDate.of(2026, 10, 10),
                dao.findById(1L, confirmed.id()).orElseThrow().analysisDate());
        assertEquals(1, dao.findById(1L, pending.id()).orElseThrow().results().size());
    }

    @Test
    void rollsBackConfirmedUpdateWhenAResultIdBelongsToAnotherAnalysis() {
        var first = dao.createPending(1L, analysis("primero.pdf", LocalDate.of(2026, 10, 10)));
        var second = dao.createPending(1L, analysis("segundo.pdf", LocalDate.of(2026, 10, 11)));
        confirm(first.id(), second.id());
        long foreignResultId = dao.findById(1L, second.id()).orElseThrow().results().getFirst().id();
        var replacement = new ConfirmedAnalysisResultUpdate(foreignResultId,
                new NewAnalysisResult(0, "Glucosa", "99", AnalysisValueType.NUMERIC, "mg/dL", null,
                        ResultClassification.UNCLASSIFIED));

        assertThrows(IllegalArgumentException.class, () -> transaction.executeWithoutResult(status ->
                dao.updateConfirmed(
                        1L, first.id(), first.version(), LocalDate.of(2026, 10, 15), List.of(replacement))));

        var unchanged = dao.findById(1L, first.id()).orElseThrow();
        assertEquals(LocalDate.of(2026, 10, 10), unchanged.analysisDate());
        assertEquals("92", unchanged.results().getFirst().value());
    }

    @Test
    void listsOnlyPatientsConfirmedAnalysesFromNewestToOldest() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        long otherPatient = jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);

        var older = dao.createPending(1L, analysis("septiembre.pdf", LocalDate.of(2026, 9, 1)));
        var sameDateFirst = dao.createPending(1L, analysis("octubre-1.pdf", LocalDate.of(2026, 10, 1)));
        var sameDateSecond = dao.createPending(1L, analysis("octubre-2.pdf", LocalDate.of(2026, 10, 1)));
        dao.createPending(1L, analysis("pendiente.pdf", LocalDate.of(2026, 11, 1)));
        var otherPatients = dao.createPending(
                otherPatient, analysis("otra-paciente.pdf", LocalDate.of(2026, 12, 1)));

        confirm(older.id(), sameDateFirst.id(), sameDateSecond.id(), otherPatients.id());

        var confirmed = dao.findConfirmedByPatientId(1L);

        assertEquals(List.of(sameDateSecond.id(), sameDateFirst.id(), older.id()),
                confirmed.stream().map(analysis -> analysis.id()).toList());
        assertTrue(confirmed.stream().allMatch(analysis -> analysis.patientId() == 1L));
        assertTrue(confirmed.stream().allMatch(analysis -> analysis.status().name().equals("CONFIRMED")));
        assertTrue(confirmed.stream().allMatch(analysis -> analysis.results().size() == 1));
    }

    @Test
    void findsOnlyPatientsConfirmedBiomarkerMeasurementsInStableChronologicalOrder() {
        long otherPatient = insertPatient();
        var older = dao.createPending(1L, analysis("septiembre.pdf", LocalDate.of(2026, 9, 1)));
        var sameDateFirst = dao.createPending(1L, analysis("octubre-1.pdf", LocalDate.of(2026, 10, 1)));
        var sameDateSecond = dao.createPending(1L, analysis("octubre-2.pdf", LocalDate.of(2026, 10, 1)));
        var withoutDate = dao.createPending(1L, analysis("sin-fecha.pdf", null));
        var pending = dao.createPending(1L, analysis("pendiente.pdf", LocalDate.of(2026, 8, 1)));
        var anotherBiomarker = dao.createPending(1L, analysis("tsh.pdf", LocalDate.of(2026, 7, 1)));
        var otherPatients = dao.createPending(
                otherPatient, analysis("otra-paciente.pdf", LocalDate.of(2026, 6, 1)));

        confirm(older.id(), sameDateFirst.id(), sameDateSecond.id(), withoutDate.id(),
                anotherBiomarker.id(), otherPatients.id());
        associateFirstResult("GLUCOSE_SERUM_PLASMA", older.id(), sameDateFirst.id(), sameDateSecond.id(),
                withoutDate.id(), pending.id(), otherPatients.id());
        associateFirstResult("TSH_SERUM_PLASMA", anotherBiomarker.id());

        var measurements = dao.findMeasurementsByBiomarkerCode(1L, "GLUCOSE_SERUM_PLASMA");

        assertEquals(List.of(older.results().getFirst().id(), sameDateFirst.results().getFirst().id(),
                        sameDateSecond.results().getFirst().id(), withoutDate.results().getFirst().id()),
                measurements.stream().map(measurement -> measurement.result().id()).toList());
        assertEquals(List.of(LocalDate.of(2026, 9, 1), LocalDate.of(2026, 10, 1),
                        LocalDate.of(2026, 10, 1)),
                measurements.stream().limit(3).map(measurement -> measurement.analysisDate()).toList());
        assertNull(measurements.getLast().analysisDate());
        assertEquals("Glucosa", measurements.getFirst().result().originalName());
        assertEquals("septiembre.pdf", measurements.getFirst().document().fileName());
        assertTrue(measurements.stream().allMatch(measurement ->
                measurement.result().association().biomarkerCode().equals("GLUCOSE_SERUM_PLASMA")));
        assertTrue(dao.findMeasurementsByBiomarkerCode(1L, "ESTRADIOL_SERUM_PLASMA").isEmpty());
    }

    @Test
    void listsOnlyPatientsPendingAnalysesFromMostRecentlyUpdated() {
        long otherPatient = insertPatient();
        var first = dao.createPending(1L, analysis("primero.pdf", LocalDate.of(2026, 10, 1)));
        var confirmed = dao.createPending(1L, analysis("confirmado.pdf", LocalDate.of(2026, 10, 2)));
        var last = dao.createPending(1L, analysis("ultimo.pdf", LocalDate.of(2026, 10, 3)));
        dao.createPending(otherPatient, analysis("otra-paciente.pdf", LocalDate.of(2026, 10, 4)));
        confirm(confirmed.id());

        var pending = dao.findPendingByPatientId(1L);

        assertEquals(List.of(last.id(), first.id()),
                pending.stream().map(analysis -> analysis.id()).toList());
        assertTrue(pending.stream().allMatch(analysis -> analysis.patientId() == 1L));
        assertTrue(pending.stream().allMatch(analysis -> analysis.status().name().equals("PENDING_REVIEW")));
    }

    @Test
    void deletesAnalysisDocumentAndEveryDependentRow() {
        var created = dao.createPending(1L, analysisWithIssues(List.of(
                ExtractionIssue.forResult(0, ExtractionIssueCode.RANGE_NOT_EXTRACTED))));
        long documentId = created.document().id();
        long resultId = created.results().getFirst().id();
        jdbc.update("""
                INSERT INTO blood_analysis_result_biomarker_candidates (result_id, biomarker_code)
                VALUES (?, 'GLUCOSE_SERUM_PLASMA')
                """, resultId);

        assertTrue(dao.deleteById(1L, created.id()));

        assertTrue(dao.findById(1L, created.id()).isEmpty());
        assertTrue(dao.findDocumentByAnalysisId(1L, created.id()).isEmpty());
        assertEquals(0, count("analysis_documents", "id", documentId));
        assertEquals(0, count("blood_analyses", "id", created.id()));
        assertEquals(0, count("blood_analysis_results", "analysis_id", created.id()));
        assertEquals(0, count("blood_analysis_extraction_issues", "analysis_id", created.id()));
        assertEquals(0, count("blood_analysis_result_biomarker_candidates", "result_id", resultId));
    }

    @Test
    void doesNotDeleteAnotherPatientsAnalysisOrDocument() {
        long otherPatient = insertPatient();
        var created = dao.createPending(1L, analysis("privado.pdf", LocalDate.of(2026, 10, 10)));

        assertFalse(dao.deleteById(otherPatient, created.id()));
        assertFalse(dao.deleteById(1L, created.id() + 999));

        assertTrue(dao.findById(1L, created.id()).isPresent());
        assertTrue(dao.findDocumentByAnalysisId(1L, created.id()).isPresent());
    }

    private int count(String table, String column, long id) {
        return jdbc.queryForObject(
                "SELECT COUNT(*) FROM " + table + " WHERE " + column + " = ?", Integer.class, id);
    }

    private NewBloodAnalysis analysis(String fileName, LocalDate date) {
        return new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument(fileName, "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                date, ExtractionStatus.COMPLETED,
                List.of(new NewAnalysisResult(0, "Glucosa", "92", AnalysisValueType.NUMERIC,
                        "mg/dL", new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                        ResultClassification.WITHIN_RANGE)));
    }

    private void confirm(long... analysisIds) {
        for (long analysisId : analysisIds) {
            jdbc.update("""
                    UPDATE blood_analyses
                    SET status = 'CONFIRMED', confirmed_at = CURRENT_TIMESTAMP
                    WHERE id = ?
                    """, analysisId);
        }
    }

    private void associateFirstResult(String biomarkerCode, long... analysisIds) {
        for (long analysisId : analysisIds) {
            jdbc.update("""
                    UPDATE blood_analysis_results
                    SET biomarker_code = ?, association_status = 'MATCHED',
                        association_reason = 'NORMALIZED_ALIAS_AND_UNIT'
                    WHERE analysis_id = ? AND position = 0
                    """, biomarkerCode, analysisId);
        }
    }

    @Test
    void findsAnalysisByIdempotencyKeyOnlyForItsPatient() {
        long otherPatient = insertPatient();
        UUID key = UUID.randomUUID();
        var created = dao.createPending(1L, pdfRequest(key, "%PDF-1.7 a"));

        assertEquals(created.id(), dao.findByIdempotencyKey(1L, key).orElseThrow().id());
        assertTrue(dao.findByIdempotencyKey(otherPatient, key).isEmpty());
        assertTrue(dao.findByIdempotencyKey(1L, UUID.randomUUID()).isEmpty());

        var otherCreated = dao.createPending(otherPatient, pdfRequest(key, "%PDF-1.7 b"));
        assertNotEquals(created.id(), otherCreated.id());
    }

    @Test
    void duplicatedIdempotencyKeyPersistsNothing() {
        UUID key = UUID.randomUUID();
        transaction.executeWithoutResult(status -> dao.createPending(1L, pdfRequest(key, "%PDF-1.7 a")));

        assertThrows(DuplicateIdempotencyKeyException.class, () -> transaction.executeWithoutResult(
                status -> dao.createPending(1L, pdfRequest(key, "%PDF-1.7 b"))));

        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM blood_analyses", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM analysis_documents", Integer.class));
    }

    private long insertPatient() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        return jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);
    }

    private static NewBloodAnalysis pdfRequest(UUID key, String content) {
        return new NewBloodAnalysis(key,
                new NewAnalysisDocument("laboratorio.pdf", "application/pdf", content.getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.FAILED, List.of());
    }
}
