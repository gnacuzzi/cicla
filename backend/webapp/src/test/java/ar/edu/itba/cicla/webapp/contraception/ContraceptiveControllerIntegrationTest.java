package ar.edu.itba.cicla.webapp.contraception;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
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
class ContraceptiveControllerIntegrationTest {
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
    @Autowired JdbcTemplate jdbc;
    @Autowired ObjectMapper json;
    private static final String PASSWORD = "Luna sobre el rio 42!";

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
    void selectionsAreIdempotentAndChangesPreserveHistoryAndSession() throws Exception {
        long patient = account("contraception-history@example.com");
        String token = token("contraception-history@example.com");
        var methods = request("GET", "/api/contraception/methods", token, null);
        assertEquals(200, methods.statusCode());
        assertEquals(8, json.readTree(methods.body()).size());
        assertFalse(methods.body().contains("CONDOM"));
        assertTrue(methods.headers().firstValue("Cache-Control").orElse("").contains("no-store"));
        assertEquals(204, request("GET", "/api/contraception/current", token, null).statusCode());
        assertEquals("[]", request("GET", "/api/contraception/history", token, null).body());
        var first = request("PUT", "/api/contraception/current", token,
                "{\"methodCode\":\" pill \",\"methodName\":\" Marca   A \"}");
        assertEquals(200, first.statusCode());
        var initial = json.readTree(first.body());
        assertEquals("PILL", initial.get("methodCode").asText());
        assertEquals("Marca A", initial.get("methodName").asText());
        assertEquals(patient, initial.get("patientId").asLong());
        assertEquals(initial, json.readTree(request("PUT", "/api/contraception/current", token,
                "{\"methodCode\":\"PILL\",\"methodName\":\"Marca A\"}").body()));
        var changed = request("PUT", "/api/contraception/current", token,
                "{\"methodCode\":\"PILL\",\"methodName\":\"Marca B\"}");
        assertEquals(200, changed.statusCode());
        var current = json.readTree(changed.body());
        assertNotEquals(initial.get("id"), current.get("id"));
        var history = json.readTree(request("GET", "/api/contraception/history", token, null).body());
        assertEquals(2, history.size());
        assertEquals("Marca A", history.get(1).get("methodName").asText());
        assertEquals(initial.get("selectedAt"), history.get(1).get("selectedAt"));
        assertEquals(current.get("selectedAt"), history.get(1).get("endedAt"));
        assertFalse(history.get(1).get("current").asBoolean());
        var none = request("PUT", "/api/contraception/current", token, "{\"methodCode\":\"NONE\"}");
        assertEquals(200, none.statusCode());
        assertTrue(json.readTree(none.body()).get("methodName").isNull());
        assertEquals(3, jdbc.queryForObject("SELECT count(*) FROM patient_contraceptive_history WHERE patient_id = ?", Integer.class, patient));
        assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
    }

    @Test
    void sessionDeterminesPatientRegardlessOfClientIdentity() throws Exception {
        long owner = account("contraception-owner@example.com");
        long other = account("contraception-other@example.com");
        String ownerToken = token("contraception-owner@example.com");
        String otherToken = token("contraception-other@example.com");
        var saved = request("PUT", "/api/contraception/current", ownerToken, "{\"methodCode\":\"PILL\"}");
        assertEquals(200, saved.statusCode());
        assertEquals(204, request("GET", "/api/contraception/current?patientId=" + owner, otherToken, null).statusCode());
        assertEquals("[]", request("GET", "/api/contraception/history?patientId=" + owner, otherToken, null).body());
        var response = request("PUT", "/api/contraception/current", otherToken,
                json.writeValueAsString(Map.of("methodCode", "OTHER", "methodName", "Otro método",
                        "patientId", owner, "id", 999, "selectedAt", "2099-01-01T00:00:00Z", "endedAt", "2099-01-02T00:00:00Z")));
        assertEquals(200, response.statusCode());
        var body = json.readTree(response.body());
        assertEquals(other, body.get("patientId").asLong());
        assertTrue(body.get("endedAt").isNull());
        assertNotEquals("2099-01-01T00:00:00Z", body.get("selectedAt").asText());
        assertEquals(json.readTree(saved.body()), json.readTree(request("GET", "/api/contraception/current", ownerToken, null).body()));
    }

    @Test
    void badRequestsPreserveDataAndSession() throws Exception {
        account("contraception-validation@example.com");
        String token = token("contraception-validation@example.com");
        var original = request("PUT", "/api/contraception/current", token, "{\"methodCode\":\"IUD\"}");
        assertEquals(200, original.statusCode());
        for (String body : new String[]{"{}", "null", "[]", "{", "{\"methodCode\":\"OTHER\"}",
                "{\"methodCode\":\"NONE\",\"methodName\":\"Marca\"}", "{\"methodCode\":\"UNKNOWN\"}",
                "{\"methodCode\":\"CONDOM\"}", json.writeValueAsString(Map.of("methodCode", "PILL", "methodName", "a".repeat(101)))}) {
            assertEquals(400, request("PUT", "/api/contraception/current", token, body).statusCode(), body);
            assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
        }
        assertEquals(json.readTree(original.body()), json.readTree(request("GET", "/api/contraception/current", token, null).body()));
        assertEquals(1, json.readTree(request("GET", "/api/contraception/history", token, null).body()).size());
        assertEquals(405, request("POST", "/api/contraception/current", token, "{}").statusCode());
        assertEquals(404, request("GET", "/api/contraception/missing", token, null).statusCode());
        assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
    }

    @Test
    void persistenceFailureRollsBackAndAllowsRetryWithSameSession() throws Exception {
        account("contraception-rollback@example.com");
        String token = token("contraception-rollback@example.com");
        var original = request("PUT", "/api/contraception/current", token, "{\"methodCode\":\"PILL\"}");
        assertEquals(200, original.statusCode());
        jdbc.execute("ALTER TABLE patient_contraceptive_history ADD CONSTRAINT test_failure CHECK (method_name IS NULL OR method_name <> 'Forced failure')");
        try {
            assertEquals(500, request("PUT", "/api/contraception/current", token,
                    "{\"methodCode\":\"IUD\",\"methodName\":\"Forced failure\"}").statusCode());
            assertEquals(json.readTree(original.body()), json.readTree(request("GET", "/api/contraception/current", token, null).body()));
            assertEquals(1, json.readTree(request("GET", "/api/contraception/history", token, null).body()).size());
            assertEquals(200, request("GET", "/api/auth/me", token, null).statusCode());
        } finally {
            jdbc.execute("ALTER TABLE patient_contraceptive_history DROP CONSTRAINT test_failure");
        }
        assertEquals(200, request("PUT", "/api/contraception/current", token, "{\"methodCode\":\"IUD\"}").statusCode());
    }

    @Test
    void routesRequireValidAuthentication() throws Exception {
        for (String token : new String[]{null, "invalid-token"}) {
            for (String path : new String[]{"/methods", "/current", "/history"}) {
                assertEquals(401, request("GET", "/api/contraception" + path, token, null).statusCode());
            }
            assertEquals(401, request("PUT", "/api/contraception/current", token, "{\"methodCode\":\"PILL\"}").statusCode());
        }
    }
}
