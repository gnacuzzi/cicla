package ar.edu.itba.cicla.persistence.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import java.nio.charset.StandardCharsets;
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
        var request = new NewOtherStudy(UUID.randomUUID(), document);
        var created = dao.create(1L, request);

        assertTrue(created.id() > 0);
        assertEquals(1L, created.patientId());
        assertEquals(document.fileName(), created.name());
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
                new NewOtherStudy(UUID.randomUUID(), new NewAnalysisDocument(" ", "application/pdf", new byte[]{1}))));
        assertEquals(1L, count("analysis_documents"));
    }

    @Test
    void rejectsNonPdfContentType() {
        assertThrows(DataIntegrityViolationException.class, () -> dao.create(1L,
                new NewOtherStudy(UUID.randomUUID(), new NewAnalysisDocument("imagen.png", "image/png", new byte[]{1}))));
        assertEquals(0L, count("analysis_documents"));
        assertEquals(0L, count("other_studies"));
    }

    @ParameterizedTest
    @ValueSource(ints = {0, 10485761})
    void rejectsInvalidDocumentSizes(int size) {
        assertThrows(DataIntegrityViolationException.class, () -> dao.create(1L,
                new NewOtherStudy(UUID.randomUUID(), new NewAnalysisDocument("estudio.pdf", "application/pdf", new byte[size]))));
        assertEquals(0L, count("analysis_documents"));
        assertEquals(0L, count("other_studies"));
    }

    @Test
    void acceptsMaximumDocumentSize() {
        var created = dao.create(1L, new NewOtherStudy(UUID.randomUUID(),
                new NewAnalysisDocument("estudio.pdf", "application/pdf", new byte[10485760])));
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

    private NewOtherStudy request(UUID key) {
        return new NewOtherStudy(key, new NewAnalysisDocument("ecografia.pdf", "application/pdf",
                "%PDF-1.7 original".getBytes(StandardCharsets.UTF_8)));
    }

    private long insertPatient() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        return jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);
    }

    private long count(String table) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table, Long.class);
    }
}
