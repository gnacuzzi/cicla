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
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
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

    @BeforeEach
    void setup() {
        var dataSource = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        Flyway.configure().dataSource(dataSource).cleanDisabled(false).load().clean();
        Flyway.configure().dataSource(dataSource).load().migrate();
        jdbc = new JdbcTemplate(dataSource);
        dao = new BloodAnalysisJdbcDao(jdbc);
    }

    @Test
    void createsPendingAnalysisWithImmutableDocumentAndAssociatedResults() {
        byte[] pdf = "%PDF-1.7 test".getBytes(StandardCharsets.UTF_8);
        var request = new NewBloodAnalysis(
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
        var request = new NewBloodAnalysis(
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
    void neverLoadsAnotherPatientsAnalysisOrDocument() {
        jdbc.update("INSERT INTO patients (first_name, last_name) VALUES ('Otra', 'Paciente')");
        long otherPatient = jdbc.queryForObject("SELECT max(id) FROM patients", Long.class);
        var request = new NewBloodAnalysis(
                new NewAnalysisDocument("privado.pdf", "application/pdf", "%PDF".getBytes(StandardCharsets.UTF_8)),
                null, ExtractionStatus.FAILED, List.of());
        var created = dao.createPending(1L, request);

        assertTrue(dao.findById(otherPatient, created.id()).isEmpty());
        assertTrue(dao.findDocumentByAnalysisId(otherPatient, created.id()).isEmpty());
    }
}
