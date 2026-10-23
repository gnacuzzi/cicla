package ar.edu.itba.cicla.persistence.contraception;

import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveDao;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.context.annotation.Configuration;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.EnableTransactionManagement;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import static org.junit.jupiter.api.Assertions.*;

@Testcontainers
class ContraceptiveJdbcDaoIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    private AnnotationConfigApplicationContext context;
    private ContraceptiveDao dao;
    private JdbcTemplate jdbc;
    private long otherPatient;

    @Configuration(proxyBeanMethods = false)
    @EnableTransactionManagement
    static class Transactions {}

    @BeforeEach
    void setup() {
        var source = new DriverManagerDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        var flyway = Flyway.configure().dataSource(source).cleanDisabled(false).load();
        flyway.clean();
        flyway.migrate();
        jdbc = new JdbcTemplate(source);
        otherPatient = jdbc.queryForObject("INSERT INTO patients (first_name, last_name) VALUES ('Eva', 'López') RETURNING id", Long.class);
        context = new AnnotationConfigApplicationContext();
        context.register(Transactions.class);
        context.registerBean(JdbcTemplate.class, () -> jdbc);
        context.registerBean(PlatformTransactionManager.class, () -> new DataSourceTransactionManager(source));
        context.registerBean(ContraceptiveJdbcDao.class);
        context.refresh();
        dao = context.getBean(ContraceptiveDao.class);
    }

    @AfterEach
    void closeContext() {
        if (context != null) context.close();
    }

    private ContraceptiveSelection choose(long patientId, String method, String name) {
        return dao.replaceCurrent(patientId, method, name).orElseThrow();
    }

    @Test
    void listsOnlyActiveOptionsInCatalogOrderAndCanReadRetiredDefinitions() {
        assertEquals(List.of("PILL", "VAGINAL_RING", "IUD", "IMPLANT", "INJECTION", "PATCH", "NONE", "OTHER"),
                dao.findAllActiveMethods().stream().map(method -> method.code()).toList());
        assertTrue(dao.findAllActiveMethods().stream().allMatch(method -> method.active()));
        assertEquals("Pastillas", dao.findMethodByCode("PILL").orElseThrow().displayName());
        assertFalse(dao.findMethodByCode("CONDOM").orElseThrow().active());
        assertTrue(dao.findMethodByCode("UNKNOWN").isEmpty());
        assertTrue(dao.findMethodByCode("PILL' OR '1'='1").isEmpty());
    }

    @Test
    void missingSelectionsAndPatientsReturnEmptyInsteadOfAssumingNone() {
        assertTrue(dao.findCurrent(1L).isEmpty());
        assertTrue(dao.findHistory(1L).isEmpty());
        assertTrue(dao.findCurrent(Long.MAX_VALUE).isEmpty());
        assertTrue(dao.findHistory(Long.MAX_VALUE).isEmpty());
        assertTrue(dao.replaceCurrent(Long.MAX_VALUE, "PILL", null).isEmpty());
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history", Integer.class));
    }

    @Test
    void createsTheFirstSelectionAndPreservesItsNameAndDatabaseTimestamp() {
        String name = "Nombre 'A' / variante";
        var saved = choose(1L, "PILL", name);
        assertTrue(saved.id() > 0);
        assertEquals(1L, saved.patientId());
        assertEquals("PILL", saved.method().code());
        assertEquals("Pastillas", saved.method().displayName());
        assertEquals(name, saved.methodName());
        assertNotNull(saved.selectedAt());
        assertNull(saved.endedAt());
        assertTrue(saved.current());
        assertEquals(saved, dao.findCurrent(1L).orElseThrow());
        assertEquals(List.of(saved), dao.findHistory(1L));
    }

    @Test
    void replacingTheMethodClosesOnlyTheAuthenticatedPatientsPreviousEntry() {
        var original = choose(1L, "PILL", "Nombre A");
        var other = choose(otherPatient, "IMPLANT", "Nombre ajeno");
        var updated = choose(1L, "IUD", "Variante B");
        var history = dao.findHistory(1L);
        assertEquals(2, history.size());
        assertEquals(updated, history.getFirst());
        var previous = history.getLast();
        assertEquals(original.id(), previous.id());
        assertEquals(original.selectedAt(), previous.selectedAt());
        assertEquals(original.methodName(), previous.methodName());
        assertEquals(updated.selectedAt(), previous.endedAt());
        assertFalse(previous.current());
        assertFalse(previous.endedAt().isBefore(previous.selectedAt()));
        assertEquals(updated, dao.findCurrent(1L).orElseThrow());
        assertEquals(other, dao.findCurrent(otherPatient).orElseThrow());
        assertEquals(List.of(other), dao.findHistory(otherPatient));
    }

    @Test
    void changingOnlyTheNameCreatesHistoryWhileRepeatingTheSameSelectionIsIdempotent() {
        var original = choose(1L, "PILL", "Nombre A");
        assertEquals(original, choose(1L, "PILL", "Nombre A"));
        assertEquals(1, dao.findHistory(1L).size());
        var renamed = choose(1L, "PILL", "Nombre B");
        assertNotEquals(original.id(), renamed.id());
        assertEquals(List.of("Nombre B", "Nombre A"), dao.findHistory(1L).stream()
                .map(ContraceptiveSelection::methodName).toList());
        assertEquals(renamed, choose(1L, "PILL", "Nombre B"));
        assertEquals(2, dao.findHistory(1L).size());
    }

    @Test
    void noneOtherAndUnnamedMethodsKeepTheirDifferentMeanings() {
        var unspecifiedName = choose(1L, "PILL", null);
        assertNull(unspecifiedName.methodName());
        assertEquals(unspecifiedName, choose(1L, "PILL", null));
        var custom = choose(1L, "OTHER", "Método personalizado");
        assertEquals("Método personalizado", custom.methodName());
        var none = choose(1L, "NONE", null);
        assertEquals("NONE", none.method().code());
        assertEquals("Sin método anticonceptivo", none.method().displayName());
        assertNull(none.methodName());
        assertEquals(3, dao.findHistory(1L).size());
        assertEquals(none, choose(1L, "NONE", null));
    }

    @Test
    void unknownOrRetiredMethodsDoNotCloseOrReplaceTheCurrentSelection() {
        var original = choose(1L, "PILL", "Nombre A");
        for (String code : new String[]{"UNKNOWN", "CONDOM", "PILL' OR '1'='1", null}) {
            assertTrue(dao.replaceCurrent(1L, code, null).isEmpty());
            assertEquals(original, dao.findCurrent(1L).orElseThrow());
            assertEquals(List.of(original), dao.findHistory(1L));
        }
    }

    @Test
    void invalidInsertionRollsBackClosureAndLeavesBothPatientsUnchanged() {
        var original = choose(1L, "PILL", "Nombre A");
        var other = choose(otherPatient, "IUD", null);
        assertThrows(DataIntegrityViolationException.class, () -> dao.replaceCurrent(1L, "OTHER", null));
        assertEquals(original, dao.findCurrent(1L).orElseThrow());
        assertEquals(List.of(original), dao.findHistory(1L));
        assertEquals(other, dao.findCurrent(otherPatient).orElseThrow());
        assertThrows(DataIntegrityViolationException.class, () -> dao.replaceCurrent(1L, "NONE", "No permitido"));
        assertEquals(original, dao.findCurrent(1L).orElseThrow());
        assertThrows(DataIntegrityViolationException.class, () -> dao.replaceCurrent(1L, "IUD", " "));
        assertEquals(original, dao.findCurrent(1L).orElseThrow());
    }

    @Test
    void retiredMethodsRemainReadableInPreviouslySavedHistory() {
        jdbc.update("INSERT INTO patient_contraceptive_history (patient_id, method_code) VALUES (1, 'CONDOM')");
        var legacy = dao.findCurrent(1L).orElseThrow();
        assertEquals("CONDOM", legacy.method().code());
        assertFalse(legacy.method().active());
        var current = choose(1L, "PILL", null);
        assertEquals(current, dao.findHistory(1L).getFirst());
        assertEquals(legacy.id(), dao.findHistory(1L).getLast().id());
        assertNotNull(dao.findHistory(1L).getLast().endedAt());
    }

    @Test
    void concurrentFirstSelectionsLeaveOneCurrentAndAConsistentHistory() throws Exception {
        var results = race(() -> choose(1L, "PILL", "Nombre A"), () -> choose(1L, "IUD", "Nombre B"));
        assertNotEquals(results.getFirst().id(), results.getLast().id());
        var history = dao.findHistory(1L);
        assertEquals(2, history.size());
        assertEquals(1, history.stream().filter(ContraceptiveSelection::current).count());
        assertEquals(history.getFirst(), dao.findCurrent(1L).orElseThrow());
        assertEquals(history.getFirst().selectedAt(), history.getLast().endedAt());
        assertFalse(history.getLast().endedAt().isBefore(history.getLast().selectedAt()));
    }

    @Test
    void concurrentIdenticalSelectionsCreateOnlyOneEntry() throws Exception {
        var results = race(() -> choose(1L, "PILL", "Nombre A"), () -> choose(1L, "PILL", "Nombre A"));
        assertEquals(results.getFirst(), results.getLast());
        assertEquals(List.of(results.getFirst()), dao.findHistory(1L));
    }

    private List<ContraceptiveSelection> race(Callable<ContraceptiveSelection> first,
                                             Callable<ContraceptiveSelection> second) throws Exception {
        var ready = new CountDownLatch(2);
        var start = new CountDownLatch(1);
        try (var executor = Executors.newFixedThreadPool(2)) {
            var jobs = List.of(first, second).stream().map(action -> executor.submit(() -> {
                ready.countDown();
                if (!start.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("Concurrent test did not start");
                return action.call();
            })).toList();
            assertTrue(ready.await(10, TimeUnit.SECONDS));
            start.countDown();
            return List.of(jobs.getFirst().get(10, TimeUnit.SECONDS), jobs.getLast().get(10, TimeUnit.SECONDS));
        }
    }
}
