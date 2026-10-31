package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import ar.edu.itba.cicla.persistence.study.OtherStudyJdbcDao;
import ar.edu.itba.cicla.services.study.OtherStudyServiceImpl;
import java.io.ByteArrayOutputStream;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.aopalliance.intercept.MethodInterceptor;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.aop.framework.ProxyFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.annotation.AnnotationTransactionAttributeSource;
import org.springframework.transaction.interceptor.TransactionInterceptor;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;

/** Proxies transaccionales reales y PostgreSQL descartable; no usa la base de desarrollo. */
@Testcontainers
class OtherStudyNamePolicyIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    private static final LocalDate DATE = LocalDate.of(2026, 10, 10);
    private static final StudyCategory CATEGORY = StudyCategory.ULTRASOUND;
    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-10-30T12:00:00Z"), ZoneOffset.UTC);
    private final AtomicReference<LockGate> nextLock = new AtomicReference<>();
    private final AtomicReference<LockGate> nextUploadRead = new AtomicReference<>();
    private JdbcTemplate jdbc;
    private OtherStudyDao dao;
    private OtherStudyService service;
    private byte[] pdf;

    @BeforeEach
    void setup() throws Exception {
        var dataSource = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        var flyway = Flyway.configure().dataSource(dataSource).cleanDisabled(false).load();
        flyway.clean();
        flyway.migrate();
        jdbc = new JdbcTemplate(dataSource);
        var manager = new DataSourceTransactionManager(dataSource);
        var daoProxy = new ProxyFactory(new OtherStudyJdbcDao(jdbc));
        daoProxy.addAdvice(new TransactionInterceptor(manager, new AnnotationTransactionAttributeSource()));
        daoProxy.addAdvice((MethodInterceptor) invocation -> {
            var gate = switch (invocation.getMethod().getName()) {
                case "lockPatient" -> nextLock.getAndSet(null);
                case "findByIdempotencyKey" -> nextUploadRead.getAndSet(null);
                default -> null;
            };
            var result = invocation.proceed();
            if (gate != null) {
                gate.acquired.countDown();
                if (!gate.release.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("Operation gate timed out");
            }
            return result;
        });
        dao = (OtherStudyDao) daoProxy.getProxy();
        var serviceProxy = new ProxyFactory(new OtherStudyServiceImpl(dao, CLOCK, (document, extract) -> {
            ar.edu.itba.cicla.services.analysis.PdfDocumentValidator.validate(document);
            return ar.edu.itba.cicla.model.analysis.ExtractedAnalysis.failed();
        }, manager));
        serviceProxy.addAdvice(new TransactionInterceptor(manager, new AnnotationTransactionAttributeSource()));
        service = (OtherStudyService) serviceProxy.getProxy();
        try (var document = new PDDocument(); var output = new ByteArrayOutputStream()) {
            document.addPage(new PDPage());
            document.save(output);
            pdf = output.toByteArray();
        }
    }

    @Test
    void concurrentUploadsChooseDistinctNamesAndPreserveOriginalBytes() throws Exception {
        var names = race(() -> upload("Control.pdf").name(), () -> upload("  CONTROL.PDF").name());
        assertEquals(List.of("Control.pdf", "  CONTROL.PDF (2)"), names);
        assertEquals(2L, count("other_studies"));
        assertEquals(2L, count("analysis_documents"));
        for (var study : service.findByPatientId(1L)) {
            var original = service.findDocumentByStudyId(1L, study.id()).orElseThrow();
            assertArrayEquals(pdf, original.content());
            assertTrue(List.of("Control.pdf", "  CONTROL.PDF").contains(original.metadata().fileName()));
        }
    }

    @ParameterizedTest
    @ValueSource(booleans = {true, false})
    void editAndCreationUseTheSamePatientLockInBothOrders(boolean editFirst) throws Exception {
        var existing = upload("Anterior.pdf");
        Callable<String> edit = () -> {
            try {
                return service.update(1L, existing.id(), "  CONTROL.PDF  ", DATE, CATEGORY).orElseThrow().name();
            } catch (DuplicateStudyNameException exception) {
                return "DUPLICATE";
            }
        };
        Callable<String> create = () -> upload("Control.pdf").name();
        var names = editFirst ? race(edit, create) : race(create, edit);
        assertEquals(editFirst ? List.of("CONTROL.PDF", "Control.pdf (2)")
                : List.of("Control.pdf", "DUPLICATE"), names);
        assertEquals(2L, count("other_studies"));
        assertEquals(2L, count("analysis_documents"));
        assertArrayEquals(pdf, service.findDocumentByStudyId(1L, existing.id()).orElseThrow().content());
    }

    @Test
    void concurrentEditsCannotClaimTheSameName() throws Exception {
        var first = upload("Primero.pdf");
        var second = upload("Segundo.pdf");
        var names = race(
                () -> service.update(1L, first.id(), "Control", DATE, CATEGORY).orElseThrow().name(),
                () -> {
                    try {
                        service.update(1L, second.id(), "  CONTROL  ", DATE, CATEGORY);
                        return "unexpected success";
                    } catch (DuplicateStudyNameException exception) {
                        return "DUPLICATE";
                    }
                });
        assertEquals(List.of("Control", "DUPLICATE"), names);
        assertEquals(second, dao.findById(1L, second.id()).orElseThrow());
    }

    @Test
    void concurrentRetryUsesOneDocumentAndKeepsLaterEdits() throws Exception {
        var key = UUID.randomUUID();
        var document = document("Original.pdf");
        var ids = race(() -> service.upload(1L, key, document, DATE, CATEGORY).id(),
                () -> service.upload(1L, key, document, DATE, CATEGORY).id());
        assertEquals(ids.getFirst(), ids.getLast());
        var edited = service.update(1L, ids.getFirst(), "Corregido", DATE.minusDays(1), StudyCategory.MRI).orElseThrow();
        assertEquals(edited, service.upload(1L, key, document, DATE, CATEGORY));
        assertThrows(IdempotencyKeyReusedException.class,
                () -> service.upload(1L, key, document, edited.studyDate(), edited.category()));
        assertEquals(1L, count("other_studies"));
        assertEquals(1L, count("analysis_documents"));
    }

    @Test
    void retryAfterAConcurrentDeletionRechecksTheKeyInsteadOfReportingDifferentMetadata() throws Exception {
        var key = UUID.randomUUID();
        var document = document("Original.pdf");
        var original = service.upload(1L, key, document, DATE, CATEGORY);
        var read = new LockGate();
        nextUploadRead.set(read);
        try (var executor = Executors.newSingleThreadExecutor()) {
            var retry = executor.submit(() -> service.upload(1L, key, document, DATE, CATEGORY));
            try {
                assertTrue(read.acquired.await(5, TimeUnit.SECONDS));
                assertTrue(service.deleteById(1L, original.id()));
                read.release.countDown();

                var recreated = retry.get(10, TimeUnit.SECONDS);
                assertNotEquals(original.id(), recreated.id());
                assertEquals(original.name(), recreated.name());
                assertArrayEquals(pdf, service.findDocumentByStudyId(1L, recreated.id()).orElseThrow().content());
                assertEquals(1L, count("other_studies"));
                assertEquals(1L, count("analysis_documents"));
            } finally {
                read.release.countDown();
                nextUploadRead.set(null);
            }
        }
    }

    @Test
    void concurrentReuseWithDifferentMetadataIsRejectedWithoutAnOrphan() throws Exception {
        var key = UUID.randomUUID();
        var document = document("Original.pdf");
        var results = race(() -> service.upload(1L, key, document, DATE, CATEGORY).name(), () -> {
            try {
                service.upload(1L, key, document, DATE.minusDays(1), CATEGORY);
                return "unexpected success";
            } catch (IdempotencyKeyReusedException exception) {
                return "REUSED";
            }
        });
        assertEquals(List.of("Original.pdf", "REUSED"), results);
        assertEquals(1L, count("analysis_documents"));
    }

    @Test
    void usesExistingSqlComparisonAndPreservesLegacyDuplicatesAndPatientIsolation() {
        var first = upload("Ecografía.pdf");
        assertEquals("  ECOGRAFÍA.PDF (2)", upload("  ECOGRAFÍA.PDF").name());
        assertEquals("Ecografi\u0301a.pdf", upload("Ecografi\u0301a.pdf").name());
        // Datos legados repetidos siguen admitidos: no hay restricción nueva ni renombrado masivo.
        var legacy = dao.create(1L, new NewOtherStudy(UUID.randomUUID(), document("Legado.pdf"), DATE, CATEGORY), first.name());
        assertEquals("Ecografía.pdf (3)", upload("Ecografía.pdf").name());
        assertEquals(first, dao.findById(1L, first.id()).orElseThrow());
        assertEquals(first.name(), dao.findById(1L, legacy.id()).orElseThrow().name());
        jdbc.update("INSERT INTO patients (id,first_name,last_name) VALUES (999,'Otra','Sintética')");
        assertEquals("Ecografía.pdf", service.upload(999L, UUID.randomUUID(), document("Ecografía.pdf"), DATE, CATEGORY).name());
        assertTrue(service.update(999L, first.id(), "Ajeno", DATE, CATEGORY).isEmpty());
        assertTrue(service.findDocumentByStudyId(999L, first.id()).isEmpty());
        assertTrue(service.update(1L, Long.MAX_VALUE, "Falta", DATE, CATEGORY).isEmpty());
        // Excluye el propio ID al editar, pero no otro registro legado con el mismo nombre.
        assertThrows(DuplicateStudyNameException.class,
                () -> service.update(1L, first.id(), "  ECOGRAFÍA.PDF  ", DATE, CATEGORY));
        var distinct = upload("Distinto.pdf");
        assertEquals("DISTINTO.PDF", service.update(1L, distinct.id(), "DISTINTO.PDF", DATE, CATEGORY).orElseThrow().name());
    }

    @Test
    void persistenceFailureRollsBackBothDocumentAndStudy() {
        jdbc.execute("""
                CREATE FUNCTION reject_study_insert() RETURNS trigger AS $$
                BEGIN RAISE EXCEPTION 'Synthetic insertion failure'; END;
                $$ LANGUAGE plpgsql
                """);
        jdbc.execute("CREATE TRIGGER reject_insert BEFORE INSERT ON other_studies FOR EACH ROW EXECUTE FUNCTION reject_study_insert()");
        assertThrows(org.springframework.dao.DataAccessException.class, () -> upload("Fallido.pdf"));
        assertEquals(0L, count("other_studies"));
        assertEquals(0L, count("analysis_documents"));
    }

    private OtherStudy upload(String name) {
        return service.upload(1L, UUID.randomUUID(), document(name), DATE, CATEGORY);
    }

    private NewAnalysisDocument document(String name) {
        return new NewAnalysisDocument(name, "application/pdf", pdf);
    }

    private long count(String table) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table, Long.class);
    }

    private <T> List<T> race(Callable<T> first, Callable<T> second) throws Exception {
        var gate = new LockGate();
        nextLock.set(gate);
        try (var executor = Executors.newFixedThreadPool(2)) {
            var a = executor.submit(first);
            try {
                assertTrue(gate.acquired.await(10, TimeUnit.SECONDS), "First operation did not acquire patient lock");
                var b = executor.submit(second);
                // Verifica bloqueo SQL real antes de liberar al primer escritor, sin sleeps de carrera.
                long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
                boolean blocked;
                do {
                    blocked = Boolean.TRUE.equals(jdbc.queryForObject("""
                            SELECT EXISTS (SELECT 1 FROM pg_stat_activity
                            WHERE datname = current_database() AND wait_event_type = 'Lock'
                              AND query LIKE 'SELECT id FROM patients WHERE id = %')
                            """, Boolean.class));
                    if (!blocked) Thread.sleep(10);
                } while (!blocked && System.nanoTime() < deadline);
                assertTrue(blocked, "Second operation must wait on the patient row lock");
                gate.release.countDown();
                return List.of(a.get(10, TimeUnit.SECONDS), b.get(10, TimeUnit.SECONDS));
            } finally {
                gate.release.countDown();
                nextLock.set(null);
            }
        }
    }

    private static final class LockGate {
        final CountDownLatch acquired = new CountDownLatch(1);
        final CountDownLatch release = new CountDownLatch(1);
    }
}
