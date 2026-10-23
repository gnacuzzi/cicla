package ar.edu.itba.cicla.persistence.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.UUID;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.aop.framework.ProxyFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.annotation.AnnotationTransactionAttributeSource;
import org.springframework.transaction.interceptor.TransactionInterceptor;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;

@Testcontainers
class OtherStudyJdbcDaoIntegrationTest {
    private static final LocalDate STUDY_DATE = LocalDate.of(2026, 10, 10);
    private static final StudyCategory CATEGORY = StudyCategory.ULTRASOUND;

    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    private JdbcTemplate jdbc;
    private OtherStudyDao dao;

    @BeforeEach
    void setup() {
        var dataSource = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        var flyway = Flyway.configure().dataSource(dataSource).cleanDisabled(false).load();
        flyway.clean();
        flyway.migrate();
        jdbc = new JdbcTemplate(dataSource);
        var proxy = new ProxyFactory(new OtherStudyJdbcDao(jdbc));
        proxy.addAdvice(new TransactionInterceptor(new DataSourceTransactionManager(dataSource),
                new AnnotationTransactionAttributeSource()));
        dao = (OtherStudyDao) proxy.getProxy();
    }

    @Test
    void savesOriginalPdfAndInitialNameWithMetadata() {
        byte[] bytes = "%PDF-1.7 original".getBytes(StandardCharsets.UTF_8);
        var document = new NewAnalysisDocument("Ecografía original.pdf", "application/pdf", bytes);
        var request = new NewOtherStudy(UUID.randomUUID(), document, STUDY_DATE, CATEGORY);
        var created = dao.create(1L, request);

        assertTrue(created.id() > 0);
        assertEquals(1L, created.patientId());
        assertEquals(document.fileName(), created.name());
        assertEquals(STUDY_DATE, created.studyDate());
        assertEquals(CATEGORY, created.category());
        assertEquals(document.fileName(), created.document().fileName());
        assertEquals(document.contentType(), created.document().contentType());
        assertEquals(bytes.length, created.document().sizeBytes());
        assertEquals(document.sha256(), created.document().sha256());
        assertNotNull(created.createdAt());
        assertNotNull(created.document().createdAt());
        assertEquals(created, dao.findById(1L, created.id()).orElseThrow());
        assertEquals(created, dao.findByIdempotencyKey(1L, request.idempotencyKey()).orElseThrow());
        bytes[0] = 'X';
        assertArrayEquals(document.content(), jdbc.queryForObject(
                "SELECT content FROM analysis_documents WHERE id = ?", byte[].class, created.document().id()));
        assertEquals(0L, count("blood_analyses"));
    }

    @Test
    void scopesLookupsToOwnerAndReturnsEmptyForMissingStudies() {
        long otherPatient = insertPatient();
        var request = request(UUID.randomUUID());
        var created = dao.create(1L, request);
        assertTrue(dao.findById(otherPatient, created.id()).isEmpty());
        assertTrue(dao.findByIdempotencyKey(otherPatient, request.idempotencyKey()).isEmpty());
        assertTrue(dao.findById(1L, Long.MAX_VALUE).isEmpty());
        assertTrue(dao.findByIdempotencyKey(1L, UUID.randomUUID()).isEmpty());
    }

    @Test
    void rejectsDuplicateKeyAndRollsBackDocumentThroughTransactionalProxy() {
        var request = request(UUID.randomUUID());
        var created = dao.create(1L, request);
        assertThrows(DuplicateIdempotencyKeyException.class, () -> dao.create(1L, request));
        assertEquals(1L, count("other_studies"));
        assertEquals(1L, count("analysis_documents"));
        assertEquals(created, dao.findByIdempotencyKey(1L, request.idempotencyKey()).orElseThrow());
    }

    @Test
    void allowsSameKeyForDifferentPatients() {
        var request = request(UUID.randomUUID());
        var first = dao.create(1L, request);
        var second = dao.create(insertPatient(), request);
        assertNotEquals(first.id(), second.id());
        assertNotEquals(first.document().id(), second.document().id());
        assertEquals(2L, count("analysis_documents"));
    }

    @Test
    void rejectsDocumentOwnedByAnotherPatient() {
        var created = dao.create(1L, request(UUID.randomUUID()));
        long otherPatient = insertPatient();
        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update("""
                INSERT INTO other_studies (patient_id, document_id, name, idempotency_key)
                VALUES (?, ?, 'Otro estudio', ?)
                """, otherPatient, created.document().id(), UUID.randomUUID()));
        // Cambiar solamente la paciente evita que la unicidad del documento oculte la FK de propiedad.
        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update(
                "UPDATE other_studies SET patient_id = ? WHERE id = ?", otherPatient, created.id()));
    }

    @Test
    void rejectsReusingDocumentAndRollsBackInvalidName() {
        var created = dao.create(1L, request(UUID.randomUUID()));
        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update("""
                INSERT INTO other_studies (patient_id, document_id, name, idempotency_key)
                VALUES (1, ?, 'Otro estudio', ?)
                """, created.document().id(), UUID.randomUUID()));
        assertThrows(DataIntegrityViolationException.class, () -> dao.create(1L,
                new NewOtherStudy(UUID.randomUUID(), new NewAnalysisDocument(" ", "application/pdf", new byte[]{1}), STUDY_DATE, CATEGORY)));
        assertEquals(1L, count("analysis_documents"));
    }

    @Test
    void rejectsNonPdfContentType() {
        assertThrows(DataIntegrityViolationException.class, () -> dao.create(1L,
                new NewOtherStudy(UUID.randomUUID(), new NewAnalysisDocument("imagen.png", "image/png", new byte[]{1}), STUDY_DATE, CATEGORY)));
        assertEquals(0L, count("analysis_documents"));
        assertEquals(0L, count("other_studies"));
    }

    @ParameterizedTest
    @ValueSource(ints = {0, 10485761})
    void rejectsInvalidDocumentSizes(int size) {
        assertThrows(DataIntegrityViolationException.class, () -> dao.create(1L,
                new NewOtherStudy(UUID.randomUUID(), new NewAnalysisDocument("estudio.pdf", "application/pdf", new byte[size]), STUDY_DATE, CATEGORY)));
        assertEquals(0L, count("analysis_documents"));
        assertEquals(0L, count("other_studies"));
    }

    @Test
    void acceptsMaximumDocumentSize() {
        var created = dao.create(1L, new NewOtherStudy(UUID.randomUUID(),
                new NewAnalysisDocument("estudio.pdf", "application/pdf", new byte[10485760]), STUDY_DATE, CATEGORY));
        assertEquals(10485760L, created.document().sizeBytes());
    }

    @Test
    void listsOnlyOwnedStudiesNewestFirstAndProtectsDocuments() {
        long otherPatient = insertPatient();
        var first = dao.create(1L, request(UUID.randomUUID()));
        var second = dao.create(1L, request(UUID.randomUUID()));
        dao.create(otherPatient, request(UUID.randomUUID()));
        assertEquals(java.util.List.of(second.id(), first.id()),
                dao.findByPatientId(1L).stream().map(study -> study.id()).toList());
        assertTrue(dao.findDocumentByStudyId(otherPatient, first.id()).isEmpty());
        assertTrue(dao.findDocumentByStudyId(1L, Long.MAX_VALUE).isEmpty());
        assertArrayEquals(request(UUID.randomUUID()).document().content(),
                dao.findDocumentByStudyId(1L, first.id()).orElseThrow().content());
    }

    @Test
    void upgradeKeepsLegacyPdfWithoutInventingStudyMetadata() {
        var dataSource = jdbc.getDataSource();
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).target("20").load().migrate();
        byte[] original = "%PDF legacy".getBytes(StandardCharsets.UTF_8);
        long documentId = jdbc.queryForObject("""
                INSERT INTO analysis_documents (patient_id, original_file_name, content_type, size_bytes, sha256, content)
                VALUES (1, 'legacy.pdf', 'application/pdf', ?, ?, ?) RETURNING id
                """, Long.class, original.length, "0".repeat(64), original);
        long studyId = jdbc.queryForObject("""
                INSERT INTO other_studies (patient_id, document_id, name, idempotency_key)
                VALUES (1, ?, 'legacy.pdf', ?) RETURNING id
                """, Long.class, documentId, UUID.randomUUID());
        Flyway.configure().dataSource(dataSource).load().migrate();
        var legacy = dao.findById(1L, studyId).orElseThrow();
        assertNull(legacy.studyDate());
        assertNull(legacy.category());
        var completed = dao.update(1L, studyId, "Estudio anterior", STUDY_DATE, CATEGORY).orElseThrow();
        assertEquals(STUDY_DATE, completed.studyDate());
        assertEquals(CATEGORY, completed.category());
        assertArrayEquals(original, dao.findDocumentByStudyId(1L, studyId).orElseThrow().content());
        var dated = dao.create(1L, request(UUID.randomUUID()));
        assertEquals(dated.id(), dao.findByPatientId(1L).getFirst().id());
    }

    @Test
    void ordersByStudyDateAndRejectsUnknownCategory() {
        var later = dao.create(1L, request(UUID.randomUUID()));
        var earlier = dao.create(1L, new NewOtherStudy(UUID.randomUUID(), request(UUID.randomUUID()).document(),
                STUDY_DATE.minusMonths(1), CATEGORY));
        assertEquals(java.util.List.of(later.id(), earlier.id()),
                dao.findByPatientId(1L).stream().map(study -> study.id()).toList());
        assertThrows(DataIntegrityViolationException.class, () -> jdbc.update(
                "UPDATE other_studies SET category = 'UNKNOWN' WHERE id = ?", later.id()));
    }

    @Test
    void editingMetadataPreservesOriginalPdfAndUploadIdentity() {
        UUID key = UUID.randomUUID();
        var created = dao.create(1L, request(key));
        var original = dao.findDocumentByStudyId(1L, created.id()).orElseThrow();
        var edited = dao.update(1L, created.id(), "Control de octubre", STUDY_DATE.minusDays(1), StudyCategory.MRI).orElseThrow();
        assertEquals("Control de octubre", edited.name());
        assertEquals(StudyCategory.MRI, edited.category());
        assertEquals(STUDY_DATE.minusDays(1), edited.studyDate());
        assertEquals(created.createdAt(), edited.createdAt());
        assertEquals(original.metadata(), edited.document());
        assertArrayEquals(original.content(), dao.findDocumentByStudyId(1L, created.id()).orElseThrow().content());
        assertTrue(dao.matchesUploadMetadata(1L, key, STUDY_DATE, CATEGORY));
        assertFalse(dao.matchesUploadMetadata(1L, key, edited.studyDate(), edited.category()));
        assertFalse(dao.matchesUploadMetadata(insertPatient(), key, STUDY_DATE, CATEGORY));
        assertEquals(1L, count("analysis_documents"));
    }

    @Test
    void cannotEditAnotherPatientsStudyOrAnUnknownStudy() {
        var created = dao.create(1L, request(UUID.randomUUID()));
        assertTrue(dao.update(insertPatient(), created.id(), "Ajeno", STUDY_DATE, CATEGORY).isEmpty());
        assertTrue(dao.update(1L, Long.MAX_VALUE, "Inexistente", STUDY_DATE, CATEGORY).isEmpty());
        assertEquals(created, dao.findById(1L, created.id()).orElseThrow());
    }

    @Test
    void v22CapturesPreviousUploadMetadataAndAllowsCompletingLegacyRecords() {
        var dataSource = jdbc.getDataSource();
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).target("21").load().migrate();
        byte[] original = "%PDF legacy".getBytes(StandardCharsets.UTF_8);
        long documentId = jdbc.queryForObject("""
                INSERT INTO analysis_documents (patient_id, original_file_name, content_type, size_bytes, sha256, content)
                VALUES (1, 'original.pdf', 'application/pdf', ?, ?, ?) RETURNING id
                """, Long.class, original.length, "0".repeat(64), original);
        UUID key = UUID.randomUUID();
        long id = jdbc.queryForObject("""
                INSERT INTO other_studies (patient_id, document_id, name, idempotency_key, study_date, category)
                VALUES (1, ?, 'Original', ?, ?, ?) RETURNING id
                """, Long.class, documentId, key, STUDY_DATE, CATEGORY.name());
        Flyway.configure().dataSource(dataSource).load().migrate();
        assertTrue(dao.matchesUploadMetadata(1L, key, STUDY_DATE, CATEGORY));
        dao.update(1L, id, "Corregido", STUDY_DATE.minusMonths(1), StudyCategory.OTHER);
        assertTrue(dao.matchesUploadMetadata(1L, key, STUDY_DATE, CATEGORY));
        assertArrayEquals(original, dao.findDocumentByStudyId(1L, id).orElseThrow().content());
        jdbc.update("UPDATE other_studies SET study_date = NULL, category = NULL WHERE id = ?", id);
        assertTrue(dao.update(1L, id, "Completo", STUDY_DATE, CATEGORY).isPresent());
    }

    @Test
    void studyNamesAreCaseInsensitivePerPatientAndExcludeTheEditedStudy() {
        var first = dao.create(1L, request(UUID.randomUUID()));
        var second = dao.create(1L, request(UUID.randomUUID()));
        assertEquals("ecografia.pdf (2)", second.name());
        dao.update(1L, first.id(), "Mamo", STUDY_DATE, CATEGORY);
        assertThrows(DuplicateStudyNameException.class, () -> dao.update(1L, second.id(), "  mAMo  ", STUDY_DATE, CATEGORY));
        assertEquals(second, dao.findById(1L, second.id()).orElseThrow());
        assertTrue(dao.update(1L, first.id(), "MAMO", STUDY_DATE, CATEGORY).isPresent());
        long otherPatient = insertPatient();
        var other = dao.create(otherPatient, request(UUID.randomUUID()));
        assertTrue(dao.update(otherPatient, other.id(), "Mamo", STUDY_DATE, CATEGORY).isPresent());
    }

    @Test
    void concurrentEditsCannotClaimTheSameName() throws Exception {
        var first = dao.create(1L, request(UUID.randomUUID()));
        var second = dao.create(1L, request(UUID.randomUUID()));
        var start = new java.util.concurrent.CountDownLatch(1);
        try (var executor = java.util.concurrent.Executors.newFixedThreadPool(2)) {
            java.util.concurrent.Callable<Integer> editFirst = () -> {
                start.await();
                try { dao.update(1L, first.id(), "Control", STUDY_DATE, CATEGORY); return 1; }
                catch (DuplicateStudyNameException exception) { return 0; }
            };
            java.util.concurrent.Callable<Integer> editSecond = () -> {
                start.await();
                try { dao.update(1L, second.id(), "  CONTROL  ", STUDY_DATE, CATEGORY); return 1; }
                catch (DuplicateStudyNameException exception) { return 0; }
            };
            var a = executor.submit(editFirst);
            var b = executor.submit(editSecond);
            start.countDown();
            assertEquals(1, a.get(10, java.util.concurrent.TimeUnit.SECONDS) + b.get(10, java.util.concurrent.TimeUnit.SECONDS));
        }
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM other_studies WHERE lower(trim(name)) = 'control'", Integer.class));
    }

    @Test
    void deletingAStudyRemovesItsPdfAndLeavesOtherStudiesAndBloodAnalysesUntouched() {
        var key = UUID.randomUUID();
        var removed = dao.create(1L, request(key));
        var kept = dao.create(1L, request(UUID.randomUUID()));
        long otherPatient = insertPatient();
        var foreign = dao.create(otherPatient, request(UUID.randomUUID()));
        long bloodDocument = jdbc.queryForObject("""
                INSERT INTO analysis_documents(patient_id, original_file_name, content_type, size_bytes, sha256, content)
                VALUES (1, 'blood.pdf', 'application/pdf', 1, repeat('a', 64), decode('01', 'hex')) RETURNING id
                """, Long.class);
        jdbc.update("INSERT INTO blood_analyses(patient_id, document_id, extraction_status, idempotency_key) VALUES (1, ?, 'COMPLETED', ?)", bloodDocument, UUID.randomUUID());

        assertTrue(dao.deleteById(1L, removed.id()));
        assertTrue(dao.findById(1L, removed.id()).isEmpty());
        assertTrue(dao.findByIdempotencyKey(1L, key).isEmpty());
        assertTrue(dao.findDocumentByStudyId(1L, removed.id()).isEmpty());
        assertEquals(0L, jdbc.queryForObject("SELECT count(*) FROM analysis_documents WHERE id = ?", Long.class, removed.document().id()));
        assertEquals(java.util.List.of(kept), dao.findByPatientId(1L));
        assertTrue(dao.findDocumentByStudyId(otherPatient, foreign.id()).isPresent());
        assertEquals(1L, count("blood_analyses"));
        assertEquals(3L, count("analysis_documents"));
        assertFalse(dao.deleteById(1L, removed.id()));
        assertFalse(dao.deleteById(1L, foreign.id()));
        assertFalse(dao.deleteById(1L, Long.MAX_VALUE));
        assertEquals(3L, count("analysis_documents"));
    }

    @Test
    void deletionFailureKeepsBothTheStudyAndOriginalDocument() {
        var study = dao.create(1L, request(UUID.randomUUID()));
        jdbc.execute("""
                CREATE FUNCTION reject_document_delete() RETURNS trigger AS $$
                BEGIN RAISE EXCEPTION 'Simulated deletion failure'; END;
                $$ LANGUAGE plpgsql
                """);
        jdbc.execute("CREATE TRIGGER reject_delete BEFORE DELETE ON analysis_documents FOR EACH ROW EXECUTE FUNCTION reject_document_delete()");
        assertThrows(org.springframework.dao.DataAccessException.class, () -> dao.deleteById(1L, study.id()));
        assertEquals(study, dao.findById(1L, study.id()).orElseThrow());
        assertTrue(dao.findDocumentByStudyId(1L, study.id()).isPresent());
        assertEquals(1L, count("analysis_documents"));
    }

    private NewOtherStudy request(UUID key) {
        return new NewOtherStudy(key, new NewAnalysisDocument("ecografia.pdf", "application/pdf",
                "%PDF-1.7 original".getBytes(StandardCharsets.UTF_8)), STUDY_DATE, CATEGORY);
    }

    private long insertPatient() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        return jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);
    }

    private long count(String table) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table, Long.class);
    }
}
