package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.services.auth.LoginServiceImpl;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
@Import(StudyPaginationIntegrationTest.Database.class)
class StudyPaginationIntegrationTest {
    @Container static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @Autowired JdbcTemplate jdbc;
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired MedicalHistoryBatchLoadingIntegrationTest.CountingDataSource dataSource;
    static final String BASE = "/api/medical-history/studies";

    @BeforeEach void fixture() {
        jdbc.execute("TRUNCATE patients RESTART IDENTITY CASCADE");
        jdbc.update("INSERT INTO patients (id,first_name,last_name) VALUES (101,'Sintética','Uno'),(102,'Sintética','Dos')");
        for (int p=101;p<=102;p++) {
            jdbc.update("INSERT INTO patient_accounts (patient_id,email,password_hash,email_verified_at) VALUES (?,?,'synthetic',CURRENT_TIMESTAMP)",p,p+"@example.test");
            jdbc.update("INSERT INTO patient_sessions (token_hash,patient_id,created_at,expires_at) VALUES (?,?,CURRENT_TIMESTAMP,CURRENT_TIMESTAMP+INTERVAL '1 day')",LoginServiceImpl.hash(token(p)),p);
        }
        jdbc.update("""
                INSERT INTO analysis_documents (id,patient_id,original_file_name,content_type,size_bytes,sha256,content)
                SELECT n,101,'synthetic.pdf','application/pdf',6,repeat('0',64),decode('255044462d20','hex')
                FROM generate_series(1,126) n
                """);
        jdbc.update("""
                INSERT INTO blood_analyses (id,patient_id,document_id,status,extraction_status,analysis_date,confirmed_at,idempotency_key)
                SELECT n,101,n,CASE WHEN n=26 THEN 'PENDING_REVIEW' ELSE 'CONFIRMED' END,'COMPLETED',
                    CASE WHEN n<=10 THEN DATE '2026-09-01' ELSE DATE '2026-09-02' END,
                    CASE WHEN n=26 THEN NULL ELSE TIMESTAMPTZ '2026-09-03 12:00Z' END,
                    ('00000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid FROM generate_series(1,26) n
                """);
        jdbc.update("""
                INSERT INTO blood_analysis_results (analysis_id,position,original_name,value_text,value_type,unit,
                    classification,classification_reason,biomarker_code,association_status,association_reason)
                SELECT n,r,'Glucosa sintética',n::text,'NUMERIC','mg/dl','UNCLASSIFIED','UNPARSABLE_VALUE',
                    CASE WHEN r=0 THEN 'GLUCOSE_SERUM_PLASMA' ELSE NULL END,
                    CASE WHEN r=0 THEN 'MATCHED' ELSE 'UNMATCHED' END,
                    CASE WHEN r=0 THEN 'EXACT_ALIAS_AND_UNIT' ELSE 'NO_CATALOG_MATCH' END
                FROM generate_series(1,26) n CROSS JOIN generate_series(0,2) r
                """);
        jdbc.update("""
                INSERT INTO other_studies (id,patient_id,document_id,name,study_date,category,idempotency_key)
                SELECT n,101,100+n,'Estudio '||n,
                    CASE WHEN n>20 THEN NULL WHEN n<=10 THEN DATE '2026-09-01' ELSE DATE '2026-09-02' END,
                    CASE WHEN n>20 THEN NULL ELSE 'ULTRASOUND' END,
                    ('10000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid FROM generate_series(1,25) n
                """);
    }

    private static String token(int patient) { return (patient==101 ? "a" : "b").repeat(43); }
    private MockHttpServletRequestBuilder request(String path) { return get(path).header("Authorization","Bearer "+token(101)); }
    private JsonNode read(MockHttpServletRequestBuilder request) throws Exception {
        return json.readTree(mvc.perform(request).andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray());
    }

    @Test void traversesTiesTypesAndUnknownDatesWithoutGapsOrDuplicates() throws Exception {
        var legacy = read(request("/api/medical-history"));
        var expected = new ArrayList<String>();
        for (var study : legacy.path("studies")) expected.add(study.path("type").asText()+":"+
                (study.path("type").asText().equals("BLOOD_ANALYSIS") ? study.at("/analysis/id").asLong() : study.at("/otherStudy/id").asLong()));
        var actual = new ArrayList<String>();
        String cursor = null;
        int pages=0;
        do {
            var req=request(BASE).param("limit","7");
            if(cursor!=null)req.param("cursor",cursor);
            var page=read(req);
            assertEquals(50,page.path("total").asInt());
            assertEquals(1,page.path("pendingCount").asInt());
            for(var item:page.path("items")) {
                actual.add(item.path("type").asText()+":"+item.path("id").asLong());
                if(item.path("type").asText().equals("BLOOD_ANALYSIS"))assertEquals(3,item.path("resultCount").asInt());
                assertFalse(item.has("results"));
                assertFalse(item.has("analysis"));
            }
            cursor=page.path("nextCursor").isNull()?null:page.path("nextCursor").asText();
            assertTrue(++pages<10);
        } while(cursor!=null);
        assertEquals(expected,actual);
        assertEquals(50,actual.stream().distinct().count());
        assertEquals(List.of("OTHER_STUDY:25","OTHER_STUDY:24","OTHER_STUDY:23","OTHER_STUDY:22","OTHER_STUDY:21"),actual.subList(45,50));
        assertEquals(20,read(request(BASE)).path("items").size());
        assertTrue(read(request(BASE).param("limit","100")).path("nextCursor").isNull());
    }

    @Test void filtersBeforeLimitPreservesTotalsAndScopesCursors() throws Exception {
        var page=read(request(BASE).param("categories","ULTRASOUND").param("from","2026-09-01").param("to","2026-09-01").param("limit","3"));
        assertEquals(10,page.path("total").asInt());
        assertEquals(3,page.path("items").size());
        for(var item:page.path("items"))assertEquals("OTHER_STUDY",item.path("type").asText());
        String cursor=page.path("nextCursor").asText();
        mvc.perform(request(BASE).param("cursor",cursor)).andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        mvc.perform(get(BASE).header("Authorization","Bearer "+token(102)).param("cursor",cursor)
                .param("categories","ULTRASOUND").param("from","2026-09-01").param("to","2026-09-01"))
                .andExpect(status().isBadRequest());
        assertEquals(0,read(request(BASE).param("from","2030-01-01").param("to","2030-01-02")).path("total").asInt());
        assertTrue(read(get(BASE).header("Authorization","Bearer "+token(102)).param("patientId","101")).path("items").isEmpty());
        mvc.perform(get(BASE)).andExpect(status().isUnauthorized()).andExpect(header().string("WWW-Authenticate","Bearer"));
    }

    @Test void continuationFromAnUndatedBloodStudyReachesUndatedOtherStudies() throws Exception {
        jdbc.update("""
                INSERT INTO blood_analyses (id,patient_id,document_id,status,extraction_status,analysis_date,confirmed_at,idempotency_key)
                VALUES (999,101,126,'CONFIRMED','COMPLETED',NULL,CURRENT_TIMESTAMP,?::uuid)
                ""","20000000-0000-0000-0000-000000000999");
        var first=read(request(BASE).param("limit","46"));
        assertEquals(51,first.path("total").asInt());
        var last=first.path("items").get(45);
        assertEquals("BLOOD_ANALYSIS",last.path("type").asText());
        assertEquals(999,last.path("id").asLong());
        assertTrue(last.path("date").isNull());
        var next=read(request(BASE).param("cursor",first.path("nextCursor").asText()));
        assertEquals(5,next.path("items").size());
        for(var item:next.path("items")) {
            assertEquals("OTHER_STUDY",item.path("type").asText());
            assertTrue(item.path("date").isNull());
        }
        assertTrue(next.path("nextCursor").isNull());
    }

    @Test void malformedParametersUseTheExistingEnvelope() throws Exception {
        for(String query:List.of("?limit=0","?limit=101","?limit=-1","?limit=text","?cursor=","?cursor=garbage",
                "?cursor=%%%","?categories=UNKNOWN","?from=2026-09-01","?from=2026-09-30&to=2026-09-01"))
            mvc.perform(request(BASE+query)).andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        String cursor=read(request(BASE)).path("nextCursor").asText();
        String decoded=new String(java.util.Base64.getUrlDecoder().decode(cursor),java.nio.charset.StandardCharsets.UTF_8);
        String[] parts=decoded.split("\\|",-1);
        parts[4]="invalid-date";
        String invalid=java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(
                String.join("|",parts).getBytes(java.nio.charset.StandardCharsets.UTF_8));
        mvc.perform(request(BASE).param("cursor",invalid)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
    }

    @Test void insertionFenceExcludesBackdatedUploadsAndDeletedBoundaryDoesNotSkipRows() throws Exception {
        var first=read(request(BASE).param("limit","7"));
        String cursor=first.path("nextCursor").asText();
        long removed=first.path("items").get(6).path("id").asLong();
        jdbc.update("INSERT INTO other_studies(id,patient_id,document_id,name,study_date,category,idempotency_key) VALUES (999,101,126,'Inserted',DATE '2026-09-01','ULTRASOUND',?::uuid)","20000000-0000-0000-0000-000000000999");
        jdbc.update("DELETE FROM blood_analyses WHERE id=?",removed);
        var next=read(request(BASE).param("limit","100").param("cursor",cursor));
        assertEquals(49,next.path("total").asInt());
        for(var item:next.path("items"))assertNotEquals(999,item.path("id").asLong());
        assertEquals(43,next.path("items").size());
        var refreshed=read(request(BASE).param("limit","100"));
        assertEquals(50,refreshed.path("total").asInt());
        assertTrue(refreshed.path("items").toString().contains("Inserted"));
        jdbc.update("UPDATE other_studies SET study_date=DATE '2026-09-03' WHERE id=999");
        assertEquals(999,read(request(BASE)).path("items").get(0).path("id").asLong());
    }

    @Test void overviewAndDateFilteredEvolutionStayCompleteIndependentOfThePage() throws Exception {
        dataSource.start();
        JsonNode legacy;
        List<MedicalHistoryBatchLoadingIntegrationTest.Select> legacyQueries;
        try { legacy=read(request("/api/medical-history")); }
        finally { legacyQueries=dataSource.stop(); }
        dataSource.start();
        JsonNode summary;
        List<MedicalHistoryBatchLoadingIntegrationTest.Select> queries;
        try { summary=read(request("/api/medical-history/summary")); }
        finally { queries=dataSource.stop(); }
        assertEquals(legacy.path("biomarkers"),summary.path("biomarkers"));
        assertEquals(legacy.path("menstruations"),summary.path("menstruations"));
        assertEquals(legacy.path("currentContraceptive"),summary.path("currentContraceptive"));
        assertEquals(3,summary.path("studySummaries").size());
        assertEquals(50,summary.path("studyCount").asInt());
        assertEquals(1,summary.path("pendingCount").asInt());
        assertFalse(summary.has("studies"));
        assertTrue(queries.stream().noneMatch(q->q.sql().contains("blood_analysis_result_biomarker_candidates")||q.sql().contains("blood_analysis_extraction_issues")));
        assertEquals(25,summary.at("/biomarkers/0/count").asInt());
        assertEquals(25,summary.at("/biomarkers/0/trend").size());
        var evolution=read(request("/api/biomarkers/GLUCOSE_SERUM_PLASMA/evolution").param("from","2026-09-01").param("to","2026-09-01"));
        assertEquals(10,evolution.path("measurements").size());
        var filtered=read(request("/api/medical-history/summary").param("categories","ULTRASOUND").param("from","2026-09-01").param("to","2026-09-01"));
        assertEquals(10,filtered.at("/biomarkers/0/count").asInt());
        assertEquals(10,filtered.path("studyCount").asInt());
        System.out.printf("HISTORY_OVERVIEW legacyBytes=%d summaryBytes=%d legacyQueries=%d legacyRows=%d queries=%d rows=%d%n",json.writeValueAsBytes(legacy).length,
                json.writeValueAsBytes(summary).length,legacyQueries.size(),legacyQueries.stream().mapToInt(q->q.rows().get()).sum(),
                queries.size(),queries.stream().mapToInt(q->q.rows().get()).sum());
        dataSource.start();
        try { assertEquals(7,read(request(BASE).param("limit","7")).path("items").size()); }
        finally {
            var selects=dataSource.stop();
            assertEquals(4,selects.size()); // Authentication, bounds/count, selected parent page.
            assertTrue(selects.stream().filter(q->q.sql().contains("selected as")).allMatch(q->q.rows().get()<=8));
        }
    }

    @Test void listHydrationRemainsBoundedWhenTheCollectionGrows() throws Exception {
        for (int extra : List.of(0, 1000)) {
            if (extra > 0) {
                jdbc.update("""
                        INSERT INTO analysis_documents (id,patient_id,original_file_name,content_type,size_bytes,sha256,content)
                        SELECT n,101,'synthetic.pdf','application/pdf',6,repeat('0',64),decode('255044462d20','hex')
                        FROM generate_series(2000,2999) n
                        """);
                jdbc.update("""
                        INSERT INTO other_studies (id,patient_id,document_id,name,study_date,category,idempotency_key)
                        SELECT n,101,n+1000,'Synthetic extra',DATE '2026-09-02','ULTRASOUND',
                            ('30000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid
                        FROM generate_series(1000,1999) n
                        """);
            }
            dataSource.start();
            JsonNode page;
            List<MedicalHistoryBatchLoadingIntegrationTest.Select> queries;
            try { page=read(request(BASE).param("limit","7")); }
            finally { queries=dataSource.stop(); }
            assertEquals(50+extra,page.path("total").asInt());
            assertEquals(7,page.path("items").size());
            assertEquals(4,queries.size());
            assertEquals(11,queries.stream().mapToInt(q->q.rows().get()).sum());
            System.out.printf("HISTORY_PAGE studies=%d limit=7 queries=%d rows=%d%n",50+extra,queries.size(),
                    queries.stream().mapToInt(q->q.rows().get()).sum());
        }
    }

    @TestConfiguration(proxyBeanMethods=false) static class Database {
        @Bean MedicalHistoryBatchLoadingIntegrationTest.CountingDataSource dataSource() {
            return new MedicalHistoryBatchLoadingIntegrationTest.CountingDataSource(postgres.getJdbcUrl(),postgres.getUsername(),postgres.getPassword());
        }
    }
}
