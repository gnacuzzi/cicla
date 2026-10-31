package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.PdfDocumentProcessor;
import ar.edu.itba.cicla.model.analysis.*;
import ar.edu.itba.cicla.services.auth.LoginServiceImpl;
import ar.edu.itba.cicla.webapp.CiclaBackendApplication;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.*;
import java.nio.file.Path;
import java.time.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicBoolean;
import org.apache.pdfbox.pdmodel.*;
import org.junit.jupiter.api.*;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.*;
import org.springframework.context.annotation.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.*;
import org.springframework.test.web.servlet.*;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.*;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

@SpringBootTest(classes = {CiclaBackendApplication.class, PdfProcessingCapacityIntegrationTest.Configuration.class})
@AutoConfigureMockMvc
@Testcontainers
class PdfProcessingCapacityIntegrationTest {
    @Container static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @DynamicPropertySource static void database(DynamicPropertyRegistry properties) {
        properties.add("spring.datasource.url", postgres::getJdbcUrl);
        properties.add("spring.datasource.username", postgres::getUsername);
        properties.add("spring.datasource.password", postgres::getPassword);
    }
    private static final String TOKEN = "b".repeat(43);
    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate jdbc;
    @Autowired ObjectMapper json;
    @Autowired Probe probe;
    private byte[] pdf;

    @TestConfiguration(proxyBeanMethods = false)
    static class Configuration {
        @Bean @Primary Probe processingProbe(Clock clock) { return new Probe(clock); }
    }
    static class Probe implements PdfDocumentProcessor, AutoCloseable {
        final AtomicBoolean blocked = new AtomicBoolean();
        final List<Process> children = new CopyOnWriteArrayList<>();
        volatile CountDownLatch launched;
        final IsolatedPdfDocumentProcessor processor;
        Probe(Clock clock) {
            processor = new IsolatedPdfDocumentProcessor(PdfProcessingLimits.DEFAULT,
                    new PdfProcessingCapacity(1, 1, Duration.ofSeconds(2), 128), clock, System::nanoTime, () -> {
                var child = new ProcessBuilder(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                        "-Xmx128m", "-cp", System.getProperty("java.class.path"),
                        (blocked.get() ? BlockedWorker.class : PdfProcessingWorker.class).getName())
                        .redirectError(ProcessBuilder.Redirect.DISCARD).start();
                children.add(child); launched.countDown(); return child;
            });
        }
        @Override public ExtractedAnalysis process(NewAnalysisDocument document, boolean extract) {
            assertFalse(TransactionSynchronizationManager.isActualTransactionActive(), "No transaction while waiting/processing");
            return processor.process(document, extract);
        }
        @Override public void close() { processor.close(); }
    }
    public static class BlockedWorker {
        public static void main(String[] args) throws Exception {
            PdfWorkerProtocol.readRequest(new DataInputStream(System.in));
            while (true) { try { Thread.sleep(100); } catch (InterruptedException ignored) { } }
        }
    }

    @BeforeEach void fixture() throws Exception {
        probe.blocked.set(false); probe.launched = new CountDownLatch(1); probe.children.clear();
        jdbc.execute("TRUNCATE patients RESTART IDENTITY CASCADE");
        jdbc.update("INSERT INTO patients(id,first_name,last_name) VALUES (101,'Paciente','Sintética')");
        jdbc.update("INSERT INTO patient_accounts(patient_id,email,password_hash,email_verified_at) VALUES (101,'synthetic@example.test','synthetic',CURRENT_TIMESTAMP)");
        jdbc.update("INSERT INTO patient_sessions(token_hash,patient_id,created_at,expires_at) VALUES (?,101,CURRENT_TIMESTAMP,CURRENT_TIMESTAMP+INTERVAL '1 day')", LoginServiceImpl.hash(TOKEN));
        try (var document = new PDDocument(); var output = new ByteArrayOutputStream()) {
            document.addPage(new PDPage()); document.save(output); pdf = output.toByteArray();
        }
    }

    @ParameterizedTest @ValueSource(strings = {"/api/analyses", "/api/other-studies"})
    void timeoutKillsProcessLeavesNoRowsOrLocksAndSameKeyCanRecover(String path) throws Exception {
        UUID key = UUID.randomUUID(); probe.blocked.set(true);
        try (var requests = Executors.newSingleThreadExecutor()) {
            long start = System.nanoTime();
            var response = requests.submit(() -> upload(path, key));
            assertTrue(probe.launched.await(5, TimeUnit.SECONDS));
            // Otra conexión puede bloquear la paciente durante el procesamiento de ambos tipos.
            try (var connection = Objects.requireNonNull(jdbc.getDataSource()).getConnection()) {
                connection.setAutoCommit(false);
                try (var statement = connection.createStatement()) {
                    statement.execute("SET LOCAL lock_timeout='200ms'");
                    statement.executeQuery("SELECT id FROM patients WHERE id=101 FOR UPDATE").close();
                }
                connection.rollback();
            }
            var rejected = response.get(5, TimeUnit.SECONDS);
            assertEquals(504, rejected.getResponse().getStatus());
            assertEquals("PDF_PROCESSING_TIMEOUT", json.readTree(rejected.getResponse().getContentAsByteArray()).path("code").asText());
            assertTrue(probe.children.stream().noneMatch(Process::isAlive));
            assertEmpty();
            System.out.printf("PDF_CAPACITY_TIMEOUT path=%s elapsed_ms=%d children_alive=0 rows=0%n", path,
                    TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - start));
            probe.blocked.set(false);
            var accepted = upload(path, key);
            assertEquals(201, accepted.getResponse().getStatus());
            var retry = upload(path, key);
            assertEquals(json.readTree(accepted.getResponse().getContentAsByteArray()).path("id"),
                    json.readTree(retry.getResponse().getContentAsByteArray()).path("id"));
            assertEquals(1, count("analysis_documents"));
        }
    }

    @Test void fullQueueReturns503WithoutConsumingKeyAndExistingUploadStillRecovers() throws Exception {
        UUID savedKey = UUID.randomUUID();
        assertEquals(201, upload("/api/other-studies", savedKey).getResponse().getStatus());
        probe.blocked.set(true); probe.launched = new CountDownLatch(1);
        try (var requests = Executors.newFixedThreadPool(3)) {
            var first = requests.submit(() -> upload("/api/analyses", UUID.randomUUID()));
            assertTrue(probe.launched.await(5, TimeUnit.SECONDS));
            UUID key2 = UUID.randomUUID(), key3 = UUID.randomUUID();
            var barrier = new CyclicBarrier(2);
            var second = requests.submit(() -> { barrier.await(); return upload("/api/analyses", key2); });
            var third = requests.submit(() -> { barrier.await(); return upload("/api/analyses", key3); });
            var results = List.of(second.get(5, TimeUnit.SECONDS), third.get(5, TimeUnit.SECONDS));
            var busy = results.stream().filter(r -> r.getResponse().getStatus() == 503).findFirst().orElseThrow();
            assertEquals("PDF_PROCESSING_BUSY", json.readTree(busy.getResponse().getContentAsByteArray()).path("code").asText());
            assertTrue(results.stream().anyMatch(r -> r.getResponse().getStatus() == 504));
            assertEquals(504, first.get(5, TimeUnit.SECONDS).getResponse().getStatus());
            assertEquals(0, count("blood_analyses"));
            assertEquals(1, count("analysis_documents"));
            // El reintento ya confirmado no vuelve a abrir el PDF ni usa un trabajador.
            assertEquals(201, upload("/api/other-studies", savedKey).getResponse().getStatus());
            probe.blocked.set(false);
            UUID busyKey = results.indexOf(busy) == 0 ? key2 : key3;
            assertEquals(201, upload("/api/analyses", busyKey).getResponse().getStatus());
        }
    }

    private MvcResult upload(String path, UUID key) throws Exception {
        var request = multipart(path).file(new MockMultipartFile("document", "synthetic.pdf", "application/pdf", pdf));
        request.header("Authorization", "Bearer " + TOKEN).header("Idempotency-Key", key.toString());
        if (path.equals("/api/other-studies")) request.param("studyDate", "2026-10-10").param("category", "ULTRASOUND");
        return mvc.perform(request).andReturn();
    }
    private int count(String table) { return jdbc.queryForObject("SELECT count(*) FROM " + table, Integer.class); }
    private void assertEmpty() {
        for (String table : List.of("analysis_documents", "blood_analyses", "blood_analysis_results", "other_studies"))
            assertEquals(0, count(table), table);
    }
}
