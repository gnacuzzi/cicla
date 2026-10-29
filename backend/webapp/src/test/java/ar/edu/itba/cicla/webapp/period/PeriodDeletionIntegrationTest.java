package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.LocalDate;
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
class PeriodDeletionIntegrationTest {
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
    @Autowired PeriodService periods;
    @Autowired JdbcTemplate jdbc;
    private static final String PASSWORD = "Luna sobre el rio 42!";

    private long account(String email) {
        long id = registration.register(new RegistrationData("Ana", "Pérez", email,
                LocalDate.of(2000, 3, 15), PASSWORD)).id();
        jdbc.update("UPDATE patient_accounts SET email_verified_at = CURRENT_TIMESTAMP WHERE patient_id = ?", id);
        return id;
    }

    private HttpResponse<String> request(String method, String path, String token) throws Exception {
        var builder = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + path))
                .method(method, HttpRequest.BodyPublishers.noBody());
        if (token != null) builder.header("Authorization", "Bearer " + token);
        try (var client = HttpClient.newHttpClient()) {
            return client.send(builder.build(), HttpResponse.BodyHandlers.ofString());
        }
    }

    @Test
    void deletePersistsRefreshesHistoryAndKeepsSameSessionUsable() throws Exception {
        String email = "delete-period@example.com";
        long patientId = account(email);
        String token = login.login(new LoginCredentials(email, PASSWORD)).accessToken();
        var period = periods.create(patientId, LocalDate.of(2026, 10, 8));
        jdbc.update("INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (?, '2026-10-09', 'Dolor')", patientId);

        assertEquals(204, request("DELETE", "/api/periods/" + period.id(), token).statusCode());
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM menstrual_periods WHERE id = ?", Integer.class, period.id()));
        // The symptom registered on one of its days stays.
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM symptoms WHERE patient_id = ?", Integer.class, patientId));
        var history = request("GET", "/api/periods", token);
        assertEquals(200, history.statusCode());
        assertEquals("[]", history.body());
        assertEquals(200, request("GET", "/api/auth/me", token).statusCode());
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, patientId));
        assertEquals(404, request("DELETE", "/api/periods/" + period.id(), token).statusCode());
        assertEquals(200, request("GET", "/api/auth/me", token).statusCode());
    }

    @Test
    void servletErrorsDoNotMasqueradeAsExpiredSessionsAndAnonymousRequestsStayProtected() throws Exception {
        String email = "period-error@example.com";
        long patientId = account(email);
        String token = login.login(new LoginCredentials(email, PASSWORD)).accessToken();
        var period = periods.create(patientId, LocalDate.of(2026, 10, 8));
        assertEquals(405, request("PUT", "/api/periods/" + period.id(), token).statusCode());
        assertEquals(404, request("GET", "/api/missing-resource", token).statusCode());
        assertEquals(200, request("GET", "/api/auth/me", token).statusCode());
        assertEquals(401, request("DELETE", "/api/periods/" + period.id(), null).statusCode());
        assertEquals(401, request("GET", "/error", null).statusCode());
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM menstrual_periods WHERE id = ?", Integer.class, period.id()));
    }
}
