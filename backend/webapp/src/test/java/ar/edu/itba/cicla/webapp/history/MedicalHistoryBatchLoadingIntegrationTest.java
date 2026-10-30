package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.services.auth.LoginServiceImpl;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.test.web.servlet.MockMvc;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Counts executed JDBC SELECTs, including Bearer authentication, against disposable PostgreSQL. */
@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
@Import(MedicalHistoryBatchLoadingIntegrationTest.Database.class)
class MedicalHistoryBatchLoadingIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    private static final String TOKEN = "a".repeat(43);

    @Autowired JdbcTemplate jdbc;
    @Autowired CountingDataSource dataSource;
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired BloodAnalysisDao analyses;
    @Autowired BiomarkerCatalogDao catalog;

    @BeforeEach
    void setup() {
        // This datasource is created exclusively from the test container, never application env.
        jdbc.execute("TRUNCATE patients RESTART IDENTITY CASCADE");
        jdbc.update("DELETE FROM biomarkers WHERE code LIKE 'HISTORY_TEST_%'");
        jdbc.update("INSERT INTO patients (id, first_name, last_name) VALUES (101, 'Sintética', 'Uno'), (102, 'Sintética', 'Dos')");
        jdbc.update("""
                INSERT INTO patient_accounts (patient_id, email, password_hash, email_verified_at)
                VALUES (101, 'history@example.test', 'not-a-real-password-hash', CURRENT_TIMESTAMP)
                """);
        jdbc.update("""
                INSERT INTO patient_sessions (token_hash, patient_id, created_at, expires_at)
                VALUES (?, 101, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP + INTERVAL '1 day')
                """, LoginServiceImpl.hash(TOKEN));
    }

    @ParameterizedTest
    @CsvSource({"0,0,0", "1,0,0", "1,2,1", "1,20,5", "10,20,5", "500,2,1", "501,2,1"})
    void historyPreservesContentWithQueriesBoundedByAnalysisBatches(int count, int rows, int codes)
            throws Exception {
        fixture(101, count, rows, codes);
        fixture(102, 2, 4, 2); // Same relationships in another patient's records must never leak.
        mixedHistory();

        dataSource.start();
        String body;
        List<Select> selects;
        try {
            body = mvc.perform(get("/api/medical-history").header("Authorization", "Bearer " + TOKEN)
                            .param("patientId", "102"))
                    .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        } finally {
            selects = dataSource.stop();
        }
        JsonNode history = json.readTree(body);
        assertEquals(count + 1, history.path("studies").size());
        assertEquals(1, history.path("menstruations").size());
        assertEquals("Cansancio", history.at("/menstruations/0/symptoms/0/symptom").asText());
        assertEquals(1, history.at("/menstruations/0/frequencies/0/days").asInt());
        assertTrue(history.path("currentContraceptive").isNull());
        assertEquals("OTHER_STUDY", history.path("studies").get(count).path("type").asText());
        assertTrue(history.path("studies").get(count).path("date").isNull());
        for (int i = 0; i < count; i++) {
            JsonNode analysis = history.path("studies").get(i).path("analysis");
            assertEquals(count - i, analysis.path("id").asLong()); // Equal dates, ID DESC.
            assertEquals(7, analysis.path("version").asLong());
            assertEquals(rows, analysis.path("results").size());
            assertTrue(analysis.path("extractionIssues").isEmpty());
            for (int r = 0; r < rows; r++) {
                JsonNode result = analysis.path("results").get(r);
                assertEquals((count - i) * 1000L + r, result.path("id").asLong());
                assertEquals(r % 2 == 0 ? "MATCHED" : "AMBIGUOUS",
                        result.at("/association/status").asText());
                assertEquals(r % 2 == 0 ? 0 : 2, result.at("/association/candidateCodes").size());
                if (r % 2 != 0) assertEquals(List.of("CREATININE_SERUM_PLASMA", "GLUCOSE_SERUM_PLASMA"),
                        json.convertValue(result.at("/association/candidateCodes"), List.class));
                assertEquals("1.234,5", result.path("value").asText());
                assertFalse(result.at("/referenceRange/minimumInclusive").asBoolean());
            }
        }
        assertEquals(codes, history.path("biomarkers").size());
        int measurements = count * rows / 2;
        for (JsonNode biomarker : history.path("biomarkers")) {
            assertEquals(measurements / codes, biomarker.path("count").asInt());
            assertEquals(measurements / codes, biomarker.path("trend").size());
            for (JsonNode point : biomarker.path("trend")) assertEquals(1234.5, point.asDouble());
        }
        assertTrue(selects.stream().noneMatch(s -> s.sql().matches("(?s).*\\b(?:d\\.)?content\\b.*")),
                "History must not select PDF content");
        assertEquals(1, selects.stream().filter(s -> s.sql().contains("from patient_sessions")).count());
        assertTrue(selects.stream().filter(s -> !s.sql().contains("from patient_sessions"))
                .allMatch(s -> s.isolation() == Connection.TRANSACTION_REPEATABLE_READ));
        String digest = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                .digest(body.getBytes(StandardCharsets.UTF_8)));
        System.out.printf("HISTORY_QUERIES analyses=%d results=%d codes=%d selects=%d response_sha256=%s%n",
                count, count * rows, codes, selects.size(), digest);
        assertEquals(6 + 3 * ((count + 499) / 500) + (codes == 0 ? 0 : 3), selects.size());
    }

    @ParameterizedTest
    @CsvSource({"1,2,0,2", "2,4,2,2", "10,20,3,5"})
    void pendingRelationshipsPreserveIssueAndCandidateOrderWithoutFanout(int count, int rows,
                                                                       int warnings, int candidates) {
        fixture(101, count, rows, 1);
        jdbc.update("UPDATE blood_analyses SET status = 'PENDING_REVIEW', confirmed_at = NULL WHERE patient_id = 101");
        jdbc.update("DELETE FROM blood_analysis_result_biomarker_candidates");
        jdbc.update("""
                INSERT INTO blood_analysis_result_biomarker_candidates (result_id, biomarker_code)
                SELECT r.id, b.code FROM blood_analysis_results r
                CROSS JOIN (SELECT code FROM biomarkers WHERE active ORDER BY code LIMIT ?) b
                WHERE r.association_status = 'AMBIGUOUS'
                """, candidates);
        var warningCodes = List.of("DATE_REVIEW_REQUIRED", "UNIT_NOT_EXTRACTED", "RANGE_NOT_EXTRACTED");
        for (int i = 0; i < warnings; i++) jdbc.update("""
                INSERT INTO blood_analysis_extraction_issues (analysis_id, result_position, code)
                SELECT id, ?, ? FROM blood_analyses WHERE patient_id = 101 ORDER BY id
                """, i == 0 ? null : 1, warningCodes.get(i));
        var expected = java.util.stream.LongStream.rangeClosed(1, count).map(i -> count + 1 - i)
                .mapToObj(id -> analyses.findById(101, id).orElseThrow()).toList();
        var candidateCodes = jdbc.queryForList("SELECT code FROM biomarkers WHERE active ORDER BY code LIMIT ?",
                String.class, candidates);
        dataSource.start();
        try {
            var actual = analyses.findPendingByPatientId(101);
            assertEquals(expected, actual);
            for (var analysis : actual) {
                assertEquals(warningCodes.subList(0, warnings), analysis.extractionIssues().stream()
                        .map(issue -> issue.code().name()).toList());
                assertEquals(rows, analysis.results().size());
                for (int r = 0; r < rows; r++) {
                    assertEquals(r, analysis.results().get(r).position());
                    assertEquals(r % 2 == 0 ? List.of() : candidateCodes,
                            analysis.results().get(r).association().candidateCodes());
                }
            }
        } finally {
            assertEquals(4, dataSource.stop().size());
        }
        assertTrue(analyses.findPendingByPatientId(102).isEmpty());
    }

    @Test
    void catalogLoadsCompleteDefinitionsInBoundedDeduplicatedBatchesIncludingInactiveCodes() {
        jdbc.update("""
                INSERT INTO biomarkers (code, display_name, loinc_code, loinc_version, loinc_name,
                    property, system, scale, active)
                SELECT 'HISTORY_TEST_' || lpad(n::text, 3, '0'), 'Sintético ' || n,
                    'TEST-' || n, 'synthetic', 'Synthetic only', 'test', 'test', 'test', n <> 1
                FROM generate_series(1, 501) n
                """);
        jdbc.update("""
                INSERT INTO biomarker_aliases (biomarker_code, alias, normalized_alias)
                SELECT b.code, a.alias, upper(a.alias) FROM biomarkers b
                CROSS JOIN (VALUES ('Zulu'), ('Alfa')) a(alias)
                WHERE b.code LIKE 'HISTORY_TEST_%' AND b.code <> 'HISTORY_TEST_501'
                """);
        jdbc.update("""
                INSERT INTO biomarker_units (biomarker_code, unit_alias, normalized_unit, unit_key)
                SELECT b.code, u.alias, u.alias, u.alias FROM biomarkers b
                CROSS JOIN (VALUES ('z'), ('a')) u(alias)
                WHERE b.code LIKE 'HISTORY_TEST_%' AND b.code <> 'HISTORY_TEST_501'
                """);
        var codes = new ArrayList<>(jdbc.queryForList(
                "SELECT code FROM biomarkers WHERE code LIKE 'HISTORY_TEST_%' ORDER BY code", String.class));
        codes.addAll(List.copyOf(codes));
        codes.add("MISSING_SYNTHETIC_CODE");
        dataSource.start();
        try {
            var definitions = catalog.findByCodes(codes);
            assertEquals(501, definitions.size());
            assertFalse(definitions.containsKey("MISSING_SYNTHETIC_CODE"));
            assertFalse(definitions.get("HISTORY_TEST_001").active());
            for (var definition : definitions.values()) {
                assertEquals(definition.code().equals("HISTORY_TEST_501") ? List.of() : List.of("Alfa", "Zulu"),
                        definition.aliases());
                assertEquals(definition.code().equals("HISTORY_TEST_501") ? List.of() : List.of("a", "z"),
                        definition.units().stream().map(unit -> unit.alias()).toList());
            }
        } finally {
            assertEquals(6, dataSource.stop().size());
        }
        dataSource.start();
        try {
            assertTrue(catalog.findByCodes(List.of()).isEmpty());
        } finally {
            assertTrue(dataSource.stop().isEmpty());
        }
        dataSource.start();
        try {
            assertTrue(catalog.findByCodes(List.of("MISSING_SYNTHETIC_CODE")).isEmpty());
        } finally {
            assertEquals(1, dataSource.stop().size());
        }
        dataSource.start();
        try {
            var active = catalog.findAllActive();
            assertEquals(510, active.size());
            assertTrue(active.stream().allMatch(definition -> definition.active()));
        } finally {
            assertEquals(5, dataSource.stop().size());
        }
    }

    private void mixedHistory() {
        jdbc.update("INSERT INTO menstrual_periods (patient_id, start_date, duration_days) VALUES (101, DATE '2026-09-01', 5)");
        jdbc.update("INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (101, DATE '2026-09-02', 'Cansancio')");
        document(900001, 101);
        jdbc.update("""
                INSERT INTO other_studies (id, patient_id, document_id, name, idempotency_key, created_at)
                VALUES (900001, 101, 900001, 'Estudio sintético legado', ?, TIMESTAMPTZ '2026-09-11 12:00:00Z')
                """, new java.util.UUID(0, 900001));
    }

    private void fixture(long patient, int count, int rows, int codes) {
        List<String> biomarkers = jdbc.queryForList("SELECT code FROM biomarkers WHERE active ORDER BY code LIMIT ?", String.class, codes);
        long offset = patient == 101 ? 0 : 10000;
        for (int i = 1; i <= count; i++) {
            long id = offset + i;
            document(id, patient);
            jdbc.update("""
                    INSERT INTO blood_analyses (id, patient_id, document_id, status, extraction_status,
                        analysis_date, confirmed_at, idempotency_key, version, updated_at)
                    VALUES (?, ?, ?, 'CONFIRMED', 'COMPLETED', DATE '2026-09-10',
                        TIMESTAMPTZ '2026-09-11 12:00:00Z', ?, 7, TIMESTAMPTZ '2026-09-11 12:00:00Z')
                    """, id, patient, id, new java.util.UUID(0, id));
            for (int r = 0; r < rows; r++) {
                String code = r % 2 == 0 ? biomarkers.get((r / 2) % codes) : null;
                jdbc.update("""
                        INSERT INTO blood_analysis_results (id, analysis_id, position, original_name, value_text,
                            value_type, unit, classification_reason, reference_minimum, reference_maximum, reference_original_text,
                            reference_minimum_inclusive, reference_maximum_inclusive,
                            biomarker_code, association_status, association_reason)
                        VALUES (?, ?, ?, 'Medición sintética', '1.234,5', 'NUMERIC', 'mg/dl', 'UNPARSABLE_VALUE', '70', '2000',
                            '>70 - <=2000', false, true, ?, ?, ?)
                        """, id * 1000 + r, id, r, code, code == null ? "AMBIGUOUS" : "MATCHED",
                        code == null ? "MULTIPLE_CATALOG_MATCHES" : "EXACT_ALIAS_AND_UNIT");
                if (code == null) jdbc.update("""
                        INSERT INTO blood_analysis_result_biomarker_candidates (result_id, biomarker_code)
                        VALUES (?, 'GLUCOSE_SERUM_PLASMA'), (?, 'CREATININE_SERUM_PLASMA')
                        """, id * 1000 + r, id * 1000 + r);
            }
        }
        // Use a compatible synthetic unit for every selected definition, independently of clinical catalog content.
        for (String code : biomarkers) jdbc.update("""
                INSERT INTO biomarker_units (biomarker_code, unit_alias, normalized_unit, unit_key)
                VALUES (?, 'mg/dl', 'mg/dL', 'mg/dL') ON CONFLICT DO NOTHING
                """, code);
    }

    private void document(long id, long patient) {
        byte[] bytes = "%PDF synthetic history fixture".getBytes(StandardCharsets.UTF_8);
        jdbc.update("""
                INSERT INTO analysis_documents (id, patient_id, original_file_name, content_type, size_bytes, sha256, content)
                VALUES (?, ?, 'synthetic.pdf', 'application/pdf', ?, ?, ?)
                """, id, patient, bytes.length, "0".repeat(64), bytes);
    }

    @TestConfiguration(proxyBeanMethods = false)
    static class Database {
        @Bean
        CountingDataSource dataSource() {
            return new CountingDataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        }
    }

    record Select(String sql, String executableSql, int isolation, List<Object> parameters,
                  java.util.concurrent.atomic.AtomicInteger rows) {}

    /** Test-only JDBC instrumentation: records SQL shape/isolation, never parameter values. */
    static class CountingDataSource extends DriverManagerDataSource {
        private final ThreadLocal<List<Select>> selects = new ThreadLocal<>();

        CountingDataSource(String url, String username, String password) {
            super(url, username, password);
        }

        void start() { selects.set(new ArrayList<>()); }
        List<Select> stop() {
            var result = List.copyOf(selects.get());
            selects.remove();
            return result;
        }

        @Override
        public Connection getConnection() throws java.sql.SQLException {
            Connection connection = super.getConnection();
            return (Connection) Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[]{Connection.class},
                    (proxy, method, args) -> {
                        Object result = invoke(connection, method, args);
                        if (result instanceof Statement statement) {
                            String preparedSql = args != null && args.length > 0 && args[0] instanceof String sql ? sql : null;
                            var parameters = new java.util.TreeMap<Integer, Object>();
                            return Proxy.newProxyInstance(getClass().getClassLoader(),
                                    new Class<?>[]{statement instanceof PreparedStatement ? PreparedStatement.class : Statement.class},
                                    (statementProxy, statementMethod, statementArgs) -> {
                                        if (statementMethod.getName().startsWith("set") && statementArgs != null
                                                && statementArgs.length >= 2 && statementArgs[0] instanceof Integer index) {
                                            parameters.put(index, statementMethod.getName().equals("setNull") ? null : statementArgs[1]);
                                        }
                                        Object value = invoke(statement, statementMethod, statementArgs);
                                        if (statementMethod.getName().equals("executeQuery") && selects.get() != null) {
                                            String sql = preparedSql != null ? preparedSql : (String) statementArgs[0];
                                            var select = new Select(sql.toLowerCase(java.util.Locale.ROOT), sql, connection.getTransactionIsolation(),
                                                    parameters.values().stream().toList(), new java.util.concurrent.atomic.AtomicInteger());
                                            selects.get().add(select);
                                            return Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[]{java.sql.ResultSet.class},
                                                    (resultProxy, resultMethod, resultArgs) -> {
                                                        Object resultValue = invoke(value, resultMethod, resultArgs);
                                                        if (resultMethod.getName().equals("next") && Boolean.TRUE.equals(resultValue)) select.rows().incrementAndGet();
                                                        return resultValue;
                                                    });
                                        }
                                        return value;
                                    });
                        }
                        return result;
                    });
        }

        private static Object invoke(Object target, java.lang.reflect.Method method, Object[] args) throws Throwable {
            try { return method.invoke(target, args); }
            catch (InvocationTargetException exception) { throw exception.getCause(); }
        }
    }
}
