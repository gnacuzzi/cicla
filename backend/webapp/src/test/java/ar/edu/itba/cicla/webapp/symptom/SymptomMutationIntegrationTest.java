package ar.edu.itba.cicla.webapp.symptom;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.LocalDate;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Testcontainers
class SymptomMutationIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    @DynamicPropertySource
    static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.datasource.username", postgres::getUsername);
        registry.add("spring.datasource.password", postgres::getPassword);
    }

    @LocalServerPort int port;
    @Autowired RegistrationService registration;
    @Autowired LoginService login;
    @Autowired SymptomService symptoms;
    @Autowired PeriodService periods;
    @Autowired JdbcTemplate jdbc;
    @Autowired ObjectMapper json;
    private static final String PASSWORD = "Luna sobre el rio 42!";
    private static final LocalDate DATE = LocalDate.of(2026, 10, 8);

    private long account(String email) {
        long id = registration.register(new RegistrationData("Ana", "Pérez", email,
                LocalDate.of(2000, 3, 15), PASSWORD)).id();
        jdbc.update("UPDATE patient_accounts SET email_verified_at = CURRENT_TIMESTAMP WHERE patient_id = ?", id);
        return id;
    }

    private String token(String email) {
        return login.login(new LoginCredentials(email, PASSWORD)).accessToken();
    }

    private HttpResponse<String> request(String method, String path, String token, String body) throws Exception {
        var builder = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + path))
                .method(method, body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        if (token != null) builder.header("Authorization", "Bearer " + token);
        if (body != null) builder.header("Content-Type", "application/json");
        try (var client = HttpClient.newHttpClient()) {
            return client.send(builder.build(), HttpResponse.BodyHandlers.ofString());
        }
    }

    @Test
    void editAndDeletePersistOnlyTheTargetAndKeepPeriodsAndSessionUnchanged() throws Exception {
        String email = "symptom-mutations@example.com";
        long patient = account(email);
        String token = token(email);
        var target = symptoms.create(patient, DATE, "Dolor");
        var duplicate = symptoms.create(patient, DATE, "Dolor");
        var otherDate = symptoms.create(patient, DATE.plusDays(1), "Cansancio");
        var period = periods.create(patient, DATE);
        var createdAt = jdbc.queryForObject("SELECT created_at FROM symptoms WHERE id = ?", java.sql.Timestamp.class, target.id());

        var edited = request("PATCH", "/api/symptoms/" + target.id(), token,
                "{\"symptom\":\"  Náuseas  \",\"date\":\"2027-01-01\",\"patientId\":999,\"id\":999}");
        assertEquals(200, edited.statusCode());
        var result = json.readTree(edited.body());
        assertEquals(target.id(), result.get("id").asLong());
        assertEquals(patient, result.get("patientId").asLong());
        assertEquals(DATE.toString(), result.get("date").asText());
        assertEquals("Náuseas", result.get("symptom").asText());
        var records = symptoms.list(patient, null);
        assertEquals(3, records.size());
        assertTrue(records.contains(duplicate));
        assertTrue(records.contains(otherDate));
        assertEquals(createdAt, jdbc.queryForObject("SELECT created_at FROM symptoms WHERE id = ?", java.sql.Timestamp.class, target.id()));
        assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());

        assertEquals(204, request("DELETE", "/api/symptoms/" + target.id(), token, null).statusCode());
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM symptoms WHERE id = ?", Integer.class, target.id()));
        var history = request("GET", "/api/symptoms?date=" + DATE, token, null);
        assertEquals(200, history.statusCode());
        var remaining = json.readTree(history.body());
        assertEquals(1, remaining.size());
        assertEquals(duplicate.id(), remaining.get(0).get("id").asLong());
        assertTrue(symptoms.list(patient, null).contains(otherDate));
        assertEquals(java.util.List.of(period), periods.list(patient));
        assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, patient));
    }

    @Test
    void foreignAndMissingRecordsReturn404WithoutChangingAnyPatientOrSession() throws Exception {
        long owner = account("symptom-owner@example.com");
        account("symptom-other@example.com");
        String token = token("symptom-other@example.com");
        var target = symptoms.create(owner, DATE, "Dolor");
        for (long id : new long[]{target.id(), Long.MAX_VALUE}) {
            assertEquals(404, request("PATCH", "/api/symptoms/" + id, token, "{\"symptom\":\"Cansancio\"}").statusCode());
            assertEquals(404, request("DELETE", "/api/symptoms/" + id, token, null).statusCode());
        }
        assertEquals(java.util.List.of(target), symptoms.list(owner, null));
        assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
    }

    @Test
    void invalidUpdatesReturn400AndPreserveSavedDataAndSession() throws Exception {
        String email = "symptom-invalid@example.com";
        long patient = account(email);
        String token = token(email);
        var target = symptoms.create(patient, DATE, "Dolor");
        for (String body : new String[]{"{}", "null", "{\"symptom\":null}", "{\"symptom\":\"  \"}",
                "{\"date\":\"2026-10-09\"}", "{", json.writeValueAsString(Map.of("symptom", "a".repeat(101)))}) {
            assertEquals(400, request("PATCH", "/api/symptoms/" + target.id(), token, body).statusCode());
        }
        assertEquals(java.util.List.of(target), symptoms.list(patient, null));
        assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
    }

    @Test
    void anonymousAndInvalidSessionsCannotEditOrDelete() throws Exception {
        long patient = account("symptom-auth@example.com");
        var target = symptoms.create(patient, DATE, "Dolor");
        for (String token : new String[]{null, "invalid-token"}) {
            assertEquals(401, request("PATCH", "/api/symptoms/" + target.id(), token, "{\"symptom\":\"Cansancio\"}").statusCode());
            assertEquals(401, request("DELETE", "/api/symptoms/" + target.id(), token, null).statusCode());
        }
        assertEquals(java.util.List.of(target), symptoms.list(patient, null));
    }
}
