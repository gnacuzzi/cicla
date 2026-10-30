package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.history.MedicalHistoryCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.services.auth.LoginServiceImpl;
import ar.edu.itba.cicla.webapp.history.MedicalHistoryBatchLoadingIntegrationTest.CountingDataSource;
import ar.edu.itba.cicla.webapp.history.MedicalHistoryBatchLoadingIntegrationTest.Select;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.sql.Connection;
import java.time.LocalDate;
import java.util.HexFormat;
import java.util.List;
import java.util.Set;
import java.util.stream.Stream;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
@Import(MedicalHistorySqlFiltersIntegrationTest.Database.class)
class MedicalHistorySqlFiltersIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @Autowired JdbcTemplate jdbc;
    @Autowired CountingDataSource dataSource;
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired SymptomDao symptoms;

    @BeforeEach
    void fixture() {
        jdbc.execute("TRUNCATE patients RESTART IDENTITY CASCADE");
        jdbc.update("""
                INSERT INTO patients (id, first_name, last_name)
                VALUES (101, 'Sintética', 'Uno'), (102, 'Sintética', 'Dos'), (103, 'Sin', 'Registros')
                """);
        for (int patient = 101; patient <= 103; patient++) {
            jdbc.update("""
                    INSERT INTO patient_accounts (patient_id, email, password_hash, email_verified_at)
                    VALUES (?, ?, 'synthetic-not-a-password', CURRENT_TIMESTAMP)
                    """, patient, patient + "@example.test");
            jdbc.update("""
                    INSERT INTO patient_sessions (token_hash, patient_id, created_at, expires_at)
                    VALUES (?, ?, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP + INTERVAL '1 day')
                    """, LoginServiceImpl.hash(token(patient)), patient);
        }
        jdbc.update("""
                INSERT INTO menstrual_periods (id, patient_id, start_date, duration_days) VALUES
                (1,101,'2026-08-28',5),(2,101,'2026-09-01',2),(3,101,'2026-09-25',6),
                (4,101,'2026-09-30',5),(5,101,'2026-09-30',2),(6,101,'2026-10-01',3),
                (7,101,'2026-08-01',5),(999,102,'2026-09-30',5)
                """);
        jdbc.update("""
                INSERT INTO symptoms (patient_id, symptom_date, symptom)
                SELECT 101, d::date, 'Cansancio' FROM (VALUES ('2026-08-28'),('2026-09-01'),('2026-09-02'),
                    ('2026-09-12'),('2026-09-25'),('2026-09-30'),('2026-10-01'),('2026-10-03'),('2026-10-04')) s(d)
                """);
        jdbc.update("INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (102,'2026-09-30','Solo otra paciente')");
        jdbc.update("""
                INSERT INTO patient_contraceptive_history (id, patient_id, method_code, selected_at)
                VALUES (1,101,'PILL',TIMESTAMPTZ '2026-10-15 12:00Z')
                """);
        for (long id : new long[]{11,12,13,14,15,16,17,31,32,33,34,35,36,999}) document(id, id == 999 ? 102 : 101);
        jdbc.update("""
                INSERT INTO blood_analyses (id, patient_id, document_id, status, extraction_status, analysis_date,
                    confirmed_at, idempotency_key, version)
                SELECT id, CASE WHEN id = 999 THEN 102 ELSE 101 END, id,
                    CASE WHEN id = 16 THEN 'PENDING_REVIEW' ELSE 'CONFIRMED' END, 'COMPLETED', d::date,
                    CASE WHEN id = 16 THEN NULL ELSE TIMESTAMPTZ '2026-10-02 12:00Z' END,
                    ('00000000-0000-0000-0000-' || lpad(id::text,12,'0'))::uuid, 7
                FROM (VALUES (11,'2026-09-01'),(12,'2026-09-15'),(13,'2026-09-30'),(14,'2026-08-31'),
                    (15,'2026-10-01'),(16,'2026-09-15'),(17,'2026-09-30'),(999,'2026-09-30')) a(id,d)
                """);
        jdbc.update("""
                INSERT INTO blood_analysis_results (id,analysis_id,position,original_name,value_text,value_type,
                    unit,classification,classification_reason,biomarker_code,association_status,association_reason)
                SELECT id*10,id,0,'Glucosa sintética',
                    CASE id WHEN 11 THEN '1.234,5' WHEN 12 THEN '<2.000' WHEN 13 THEN '4.500.000'
                        WHEN 14 THEN '900' WHEN 15 THEN '901' ELSE '94' END,
                    CASE WHEN id=12 THEN 'NUMERIC_BOUND' ELSE 'NUMERIC' END,
                    CASE WHEN id=13 THEN 'mg/dl' ELSE 'mg/dL' END,
                    'UNCLASSIFIED','UNPARSABLE_VALUE','GLUCOSE_SERUM_PLASMA','MATCHED','EXACT_ALIAS_AND_UNIT'
                FROM blood_analyses
                """);
        jdbc.update("""
                INSERT INTO other_studies (id,patient_id,document_id,name,study_date,category,created_at,idempotency_key)
                SELECT id,101,id,'Estudio sintético '||id,d::date,c,
                    CASE WHEN id=32 THEN TIMESTAMPTZ '2026-10-02 12:00Z' ELSE TIMESTAMPTZ '2026-10-01 12:00Z' END,
                    ('10000000-0000-0000-0000-' || lpad(id::text,12,'0'))::uuid
                FROM (VALUES (31,'2026-09-01','ULTRASOUND'),(32,'2026-09-30','MAMMOGRAPHY'),
                    (33,'2026-09-30','ULTRASOUND'),(34,NULL,NULL),(35,'2026-08-31','OTHER'),(36,'2026-10-01','MRI')) s(id,d,c)
                """);
    }

    record Scenario(String name, MedicalHistoryQuery query, List<Long> periods, List<String> studies,
                    int measurements, List<Double> trend) {
        @Override public String toString() { return name; }
    }

    static Stream<Scenario> scenarios() {
        return Stream.of(
                scenario("all",null,null,"",List.of(6L,5L,4L),"A15;S36;A17;A13;S33;S32;A12;A11;S31;A14;S35;S34",6,List.of(900.,1234.5,4500000.,94.,901.)),
                scenario("month","2026-09-01","2026-09-30","",List.of(5L,4L,3L),"A17;A13;S33;S32;A12;A11;S31",4,List.of(1234.5,4500000.,94.)),
                scenario("lower-edge","2026-09-01","2026-09-01","",List.of(2L,1L),"A11;S31",1,List.of(1234.5)),
                scenario("upper-edge","2026-09-30","2026-09-30","",List.of(5L,4L,3L),"A17;A13;S33;S32",2,List.of(4500000.,94.)),
                scenario("both-inclusive","2026-08-31","2026-09-01","",List.of(2L,1L),"A11;S31;A14;S35",2,List.of(900.,1234.5)),
                scenario("ultrasound",null,null,"ULTRASOUND",List.of(6L,5L,4L),"S33;S31",6,List.of(900.,1234.5,4500000.,94.,901.)),
                scenario("blood",null,null,"BLOOD_ANALYSIS",List.of(6L,5L,4L),"A15;A17;A13;A12;A11;A14",6,List.of(900.,1234.5,4500000.,94.,901.)),
                scenario("combined","2026-09-01","2026-09-30","BLOOD_ANALYSIS;ULTRASOUND",List.of(5L,4L,3L),"A17;A13;S33;A12;A11;S31",4,List.of(1234.5,4500000.,94.)),
                scenario("empty-studies","2026-09-01","2026-09-30","MRI",List.of(5L,4L,3L),"",4,List.of(1234.5,4500000.,94.)),
                scenario("no-periods","2026-09-15","2026-09-15","",List.of(),"A12",1,List.of()),
                scenario("empty-range","2030-01-01","2030-01-02","",List.of(),"",0,List.of()),
                scenario("gaps","2026-09-01","2026-09-25","",List.of(3L,2L,1L),"A12;A11;S31",2,List.of()),
                scenario("multi-other",null,null,"ULTRASOUND;MRI",List.of(6L,5L,4L),"S36;S33;S31",6,List.of(900.,1234.5,4500000.,94.,901.)));
    }

    private static Scenario scenario(String name, String from, String to, String categories,
                                     List<Long> periods, String studies, int count, List<Double> trend) {
        Set<MedicalHistoryCategory> selected = categories.isEmpty() ? Set.of() :
                Stream.of(categories.split(";")).map(MedicalHistoryCategory::valueOf).collect(java.util.stream.Collectors.toSet());
        return new Scenario(name, new MedicalHistoryQuery(from == null ? null : LocalDate.parse(from),
                to == null ? null : LocalDate.parse(to), selected), periods,
                studies.isEmpty() ? List.of() : List.of(studies.split(";")), count, trend);
    }

    @ParameterizedTest
    @MethodSource("scenarios")
    void historyFiltersPreserveEachSectionsContentAndOrdering(Scenario scenario) throws Exception {
        var response = read(101, scenario.query(), scenario.name());
        assertContent(response.body(), scenario);
        assertTrue(response.selects().stream().filter(s -> !s.sql().contains("patient_sessions"))
                .allMatch(s -> s.isolation() == Connection.TRANSACTION_REPEATABLE_READ));
        var periodRead = response.selects().stream().filter(s -> s.sql().contains("from menstrual_periods")).findFirst().orElseThrow();
        assertTrue(periodRead.sql().contains("limit"), "Recent periods must be limited in PostgreSQL");
        assertTrue(periodRead.rows().get() <= 3);
        if (scenario.periods().isEmpty()) assertTrue(response.selects().stream().noneMatch(s -> s.sql().contains("from symptoms")));
    }

    @Test
    void otherPatientAndPatientWithoutDataRemainIsolated() throws Exception {
        var other = read(102, MedicalHistoryQuery.all(), "other-patient").body();
        assertEquals(1, other.path("studies").size());
        assertEquals(999, other.at("/studies/0/analysis/id").asLong());
        assertEquals(999, other.at("/menstruations/0/period/id").asLong());
        assertTrue(other.path("currentContraceptive").isNull());
        var empty = read(103, MedicalHistoryQuery.all(), "empty-patient").body();
        for (String section : List.of("studies","menstruations","biomarkers")) assertTrue(empty.path(section).isEmpty());
        assertTrue(empty.path("currentContraceptive").isNull());
    }

    @Test
    void symptomsRequireOwnedPeriodIdsAndEmptyInputDoesNotQuery() {
        dataSource.start();
        try { assertTrue(symptoms.findForPeriods(101, List.of()).isEmpty()); }
        finally { assertTrue(dataSource.stop().isEmpty()); }
        assertTrue(symptoms.findForPeriods(101, List.of(999L)).isEmpty());
        assertTrue(symptoms.findForPeriods(102, List.of(4L)).isEmpty());
        assertEquals(List.of(LocalDate.parse("2026-09-01"), LocalDate.parse("2026-08-28")),
                symptoms.findForPeriods(101, List.of(1L,999L)).stream().map(s -> s.date()).toList());
    }

    @Test
    void invalidFiltersKeepTheExistingHttpContract() throws Exception {
        for (String query : List.of("?from=2026-09-01", "?to=2026-09-30",
                "?from=2026-09-30&to=2026-09-01", "?categories=UNKNOWN", "?from=not-a-date&to=2026-09-30"))
            mvc.perform(get("/api/medical-history" + query).header("Authorization", "Bearer " + token(101)))
                    .andExpect(status().isBadRequest());
    }

    @Test
    void selectiveRangeAvoidsHydratingUnrelatedHistoryAndRecordsExecutionPlans() throws Exception {
        bulkOutsideRange();
        for (String table : List.of("menstrual_periods","symptoms","blood_analyses","other_studies","analysis_documents")) jdbc.execute("ANALYZE " + table);
        var scenario = scenarios().filter(s -> s.name().equals("combined")).findFirst().orElseThrow();
        var response = read(101, scenario.query(), "large-combined");
        assertContent(response.body(), scenario);
        for (var select : response.selects()) {
            String kind = select.sql().contains("from symptoms") ? "symptoms" :
                    select.sql().contains("from menstrual_periods") ? "periods" :
                    select.sql().contains("from blood_analyses a") ? "analyses" :
                    select.sql().contains("from other_studies s") ? "studies" : null;
            if (kind != null) {
                String plan = jdbc.queryForObject("EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) " + select.executableSql(),
                        String.class, select.parameters().toArray());
                System.out.println("HISTORY_FILTER_PLAN kind=" + kind + " plan=" + plan.replaceAll("\\s+", " "));
            }
        }
        assertEquals(12, response.selects().size());
        assertTrue(response.selects().stream().mapToInt(s -> s.rows().get()).sum() < 100,
                "Selective history must not return all rows to the application");
    }

    private void assertContent(JsonNode history, Scenario scenario) {
        var periods = java.util.stream.StreamSupport.stream(history.path("menstruations").spliterator(),false)
                .map(p -> p.at("/period/id").asLong()).toList();
        assertEquals(scenario.periods(), periods);
        var studies = java.util.stream.StreamSupport.stream(history.path("studies").spliterator(),false)
                .map(s -> s.path("type").asText().equals("BLOOD_ANALYSIS") ? "A"+s.at("/analysis/id").asLong() : "S"+s.at("/otherStudy/id").asLong()).toList();
        assertEquals(scenario.studies(), studies);
        assertEquals(1, history.at("/currentContraceptive/id").asLong()); // Selected after the requested range.
        assertEquals(scenario.measurements()==0 ? 0 : 1, history.path("biomarkers").size());
        if (scenario.measurements()>0) {
            assertEquals(scenario.measurements(),history.at("/biomarkers/0/count").asInt());
            assertEquals(scenario.trend(), json.convertValue(history.at("/biomarkers/0/trend"), List.class));
        }
        for (JsonNode p : history.path("menstruations")) {
            for (JsonNode symptom : p.path("symptoms")) assertNotEquals("2026-09-12", symptom.path("date").asText());
            long id = p.at("/period/id").asLong();
            if (id==4) {
                assertEquals(4,p.path("symptoms").size()); // Includes Oct 1/3/4 even when query ends Sept 30.
                assertEquals(4,p.at("/frequencies/0/days").asInt());
            }
            if (id==1) assertEquals(2,p.path("symptoms").size()); // Includes Aug 28 when query begins Sept 1.
        }
    }

    record Response(JsonNode body, List<Select> selects) {}

    private Response read(int patient, MedicalHistoryQuery query, String label) throws Exception {
        var request = get("/api/medical-history").header("Authorization","Bearer "+token(patient)).param("patientId","9999");
        if (query.from()!=null) request.param("from",query.from().toString()).param("to",query.to().toString());
        if (!query.categories().isEmpty()) request.param("categories",query.categories().stream().map(Enum::name).toArray(String[]::new));
        byte[] body;
        List<Select> selects;
        dataSource.start();
        try { body=mvc.perform(request).andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray(); }
        finally { selects=dataSource.stop(); }
        System.out.printf("HISTORY_FILTER_QUERY case=%s selects=%d rows=%d response_sha256=%s%n",label,selects.size(),
                selects.stream().mapToInt(s -> s.rows().get()).sum(),HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(body)));
        return new Response(json.readTree(body), selects);
    }

    private static String token(int patient) { return String.valueOf((char)('a'+patient-101)).repeat(43); }

    private void document(long id, long patient) {
        byte[] content="%PDF synthetic filter fixture".getBytes(StandardCharsets.UTF_8);
        jdbc.update("""
                INSERT INTO analysis_documents (id,patient_id,original_file_name,content_type,size_bytes,sha256,content)
                VALUES (?,?,'synthetic.pdf','application/pdf',?,?,?)
                """, id,patient,content.length,"0".repeat(64),content);
    }

    private void bulkOutsideRange() {
        jdbc.update("""
                INSERT INTO analysis_documents (id,patient_id,original_file_name,content_type,size_bytes,sha256,content)
                SELECT 10000+n,101,'synthetic.pdf','application/pdf',6,repeat('0',64),decode('255044462d20','hex')
                FROM generate_series(1,1000) n
                """);
        jdbc.update("""
                INSERT INTO blood_analyses (id,patient_id,document_id,status,extraction_status,analysis_date,confirmed_at,idempotency_key)
                SELECT id,101,id,'CONFIRMED','COMPLETED',DATE '2020-01-01',TIMESTAMPTZ '2020-01-02 12:00Z',
                    ('20000000-0000-0000-0000-'||lpad(id::text,12,'0'))::uuid
                FROM analysis_documents WHERE id>10000
                """);
        jdbc.update("""
                INSERT INTO blood_analysis_results (id,analysis_id,position,original_name,value_text,value_type,
                    classification,classification_reason,biomarker_code,association_status,association_reason,unit)
                SELECT id*10,id,0,'Sintético','10','NUMERIC','UNCLASSIFIED','UNPARSABLE_VALUE',
                    'GLUCOSE_SERUM_PLASMA','MATCHED','EXACT_ALIAS_AND_UNIT','mg/dL'
                FROM blood_analyses WHERE id>10000
                """);
        jdbc.update("""
                INSERT INTO menstrual_periods (id,patient_id,start_date,duration_days)
                SELECT 10000+n,101,DATE '2010-01-01'+n,5 FROM generate_series(1,1000) n
                """);
        jdbc.update("""
                INSERT INTO symptoms (patient_id,symptom_date,symptom)
                SELECT 101,DATE '2010-01-01'+n,'Sintético fuera de rango' FROM generate_series(1,1000) n
                """);
        for (int n=1;n<=1000;n++) document(20000+n,101);
        jdbc.update("""
                INSERT INTO other_studies (id,patient_id,document_id,name,study_date,category,idempotency_key)
                SELECT id,101,id,'Sintético fuera de rango',DATE '2020-01-01','MRI',
                    ('30000000-0000-0000-0000-'||lpad(id::text,12,'0'))::uuid
                FROM analysis_documents WHERE id>20000
                """);
    }

    @TestConfiguration(proxyBeanMethods=false)
    static class Database {
        @Bean CountingDataSource dataSource() {
            return new CountingDataSource(postgres.getJdbcUrl(),postgres.getUsername(),postgres.getPassword());
        }
    }
}
