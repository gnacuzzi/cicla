package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.services.auth.LoginServiceImpl;
import java.time.*;
import java.util.Map;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.crypto.password.Pbkdf2PasswordEncoder;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {"cicla.login.per-ip-limit=1000", "cicla.login.global-limit=1000"})
@AutoConfigureMockMvc
@Testcontainers
class LoginIntegrationTest {
    @Container static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @DynamicPropertySource static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.datasource.username", postgres::getUsername);
        registry.add("spring.datasource.password", postgres::getPassword);
    }
    @Autowired LoginService login;
    @Autowired RegistrationService registration;
    @Autowired JdbcTemplate jdbc;
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired PasswordEncoder encoder;
    @MockitoBean Clock clock;
    static final Instant NOW = Instant.parse("2026-10-10T12:00:00Z");
    static final String PASSWORD = "  Luna sobre el rio 42!  ";

    @BeforeEach void setup() {
        jdbc.update("DELETE FROM patient_sessions");
        jdbc.update("DELETE FROM symptoms WHERE patient_id <> 1");
        jdbc.update("DELETE FROM menstrual_periods WHERE patient_id <> 1");
        jdbc.update("DELETE FROM patient_accounts");
        jdbc.update("DELETE FROM patients WHERE id <> 1");
        when(clock.instant()).thenReturn(NOW);
        when(clock.millis()).thenReturn(NOW.toEpochMilli());
        when(clock.getZone()).thenReturn(ZoneOffset.UTC);
    }
    long account(String email, boolean verified) {
        long id = registration.register(new RegistrationData("Ana", "Pérez", email, LocalDate.of(2000, 3, 15), PASSWORD)).id();
        if (verified) jdbc.update("UPDATE patient_accounts SET email_verified_at = ? WHERE patient_id = ?", java.sql.Timestamp.from(NOW), id);
        return id;
    }
    String body(String email, String password) throws Exception { return json.writeValueAsString(Map.of("email", email, "password", password)); }
    String bearer(String email) { return "Bearer " + login.login(new LoginCredentials(email, PASSWORD)).accessToken(); }

    @Test void loginNormalizesEmailPreservesPasswordAndPersistsOnlyHash() throws Exception {
        long id = account("ana@example.com", true);
        var response = mvc.perform(post("/api/auth/login").contentType("application/json").content(body(" ANA@EXAMPLE.COM ", PASSWORD)))
            .andExpect(status().isOk()).andExpect(header().string("Cache-Control", "no-store"))
            .andExpect(jsonPath("$.tokenType").value("Bearer"))
            .andExpect(jsonPath("$.patient.id").value(id)).andExpect(jsonPath("$.patient.status").value("VERIFIED"))
            .andExpect(jsonPath("$.patient.age").value(26))
            .andExpect(jsonPath("$.password").doesNotExist()).andExpect(jsonPath("$.patient.passwordHash").doesNotExist())
            .andReturn().getResponse();
        var data = json.readTree(response.getContentAsString());
        String token = data.get("accessToken").asText();
        assertEquals(43, token.length());
        assertEquals(NOW.plus(Duration.ofDays(30)), Instant.parse(data.get("expiresAt").asText()));
        assertEquals(LoginServiceImpl.hash(token), jdbc.queryForObject("SELECT token_hash FROM patient_sessions", String.class));
        assertFalse(response.getContentAsString().contains(PASSWORD));
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token))
            .andExpect(status().isOk()).andExpect(jsonPath("$.patient.email").value("ana@example.com"))
            .andExpect(jsonPath("$.patient.age").value(26))
            .andExpect(jsonPath("$.accessToken").doesNotExist());
        mvc.perform(post("/api/auth/login").contentType("application/json").content(body("ana@example.com", PASSWORD.strip())))
            .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    }

    @Test void meUsesAuthenticatedPatientAndRecalculatesAgeOnBirthday() throws Exception {
        long first = account("first@example.com", true);
        long second = account("second@example.com", true);
        jdbc.update("UPDATE patients SET birth_date = ? WHERE id = ?", java.sql.Date.valueOf("2000-10-11"), first);
        jdbc.update("UPDATE patients SET birth_date = ? WHERE id = ?", java.sql.Date.valueOf("1990-03-15"), second);
        String auth = bearer("first@example.com");

        mvc.perform(get("/api/auth/me").header("Authorization", auth).param("patientId", Long.toString(second)))
            .andExpect(status().isOk()).andExpect(jsonPath("$.patient.id").value(first))
            .andExpect(jsonPath("$.patient.age").value(25));

        when(clock.instant()).thenReturn(NOW.plus(Duration.ofDays(1)));
        mvc.perform(get("/api/auth/me").header("Authorization", auth))
            .andExpect(status().isOk()).andExpect(jsonPath("$.patient.age").value(26));
    }

    @Test void missingBirthDateReturnsNullAgeInLoginAndMe() throws Exception {
        long id = account("ana@example.com", true);
        jdbc.update("UPDATE patients SET birth_date = NULL WHERE id = ?", id);
        var response = mvc.perform(post("/api/auth/login").contentType("application/json")
                .content(body("ana@example.com", PASSWORD)))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.patient.age").value(org.hamcrest.Matchers.nullValue()))
            .andReturn().getResponse();
        var data = json.readTree(response.getContentAsString());
        assertTrue(data.get("patient").has("age"));
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + data.get("accessToken").asText()))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.patient.age").value(org.hamcrest.Matchers.nullValue()));
    }

    @Test void updatesOnlyAuthenticatedProfileAndReturnsRecalculatedAge() throws Exception {
        long first = account("first@example.com", true);
        long second = account("second@example.com", true);
        String auth = bearer("first@example.com");
        mvc.perform(patch("/api/auth/me").header("Authorization", auth).contentType("application/json")
                .content("{\"firstName\":\"  Pilar  \",\"lastName\":\" Frutos \",\"birthDate\":\"1999-10-11\",\"patientId\":" + second + ",\"email\":\"changed@example.com\"}"))
            .andExpect(status().isOk()).andExpect(header().string("Cache-Control", "no-store"))
            .andExpect(jsonPath("$.id").value(first)).andExpect(jsonPath("$.firstName").value("Pilar"))
            .andExpect(jsonPath("$.lastName").value("Frutos")).andExpect(jsonPath("$.birthDate").value("1999-10-11"))
            .andExpect(jsonPath("$.email").value("first@example.com")).andExpect(jsonPath("$.age").value(26));
        mvc.perform(get("/api/auth/me").header("Authorization", auth))
            .andExpect(status().isOk()).andExpect(jsonPath("$.patient.firstName").value("Pilar"))
            .andExpect(jsonPath("$.patient.age").value(26));
        assertEquals("Ana", jdbc.queryForObject("SELECT first_name FROM patients WHERE id = ?", String.class, second));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, first));
    }

    @Test void rejectsInvalidProfileEditsWithoutChangingStoredData() throws Exception {
        long id = account("ana@example.com", true);
        String auth = bearer("ana@example.com");
        for (String request : new String[]{"{}", "null",
                "{\"firstName\":\"\",\"lastName\":\"Pérez\",\"birthDate\":\"2000-03-15\"}",
                "{\"firstName\":\"Ana\",\"lastName\":\"\",\"birthDate\":\"2000-03-15\"}",
                "{\"firstName\":\"Ana\",\"lastName\":\"Pérez\",\"birthDate\":\"2026-10-11\"}",
                "{\"firstName\":\"Ana\",\"lastName\":\"Pérez\",\"birthDate\":\"2000-02-30\"}",
                "{\"firstName\":\"" + "a".repeat(101) + "\",\"lastName\":\"Pérez\",\"birthDate\":\"2000-03-15\"}"}) {
            mvc.perform(patch("/api/auth/me").header("Authorization", auth).contentType("application/json").content(request))
                .andExpect(status().isBadRequest());
        }
        mvc.perform(patch("/api/auth/me").contentType("application/json").content("{}"))
            .andExpect(status().isUnauthorized());
        assertEquals("Ana", jdbc.queryForObject("SELECT first_name FROM patients WHERE id = ?", String.class, id));
        assertEquals(LocalDate.of(2000, 3, 15), jdbc.queryForObject("SELECT birth_date FROM patients WHERE id = ?", LocalDate.class, id));
    }

    @Test void logoutRevokesOnlyCurrentSessionAndPreservesPatientData() throws Exception {
        long id = account("ana@example.com", true);
        String current = bearer("ana@example.com"), other = bearer("ana@example.com");
        mvc.perform(post("/api/periods").header("Authorization", current).contentType("application/json")
            .content("{\"startDate\":\"2026-10-01\"}")).andExpect(status().isCreated());
        mvc.perform(post("/api/auth/logout")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/logout").header("Authorization", current))
            .andExpect(status().isNoContent()).andExpect(header().string("Cache-Control", "no-store"));
        mvc.perform(get("/api/auth/me").header("Authorization", current)).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/periods").header("Authorization", current)).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/logout").header("Authorization", current)).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/auth/me").header("Authorization", other)).andExpect(status().isOk());
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, id));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM menstrual_periods WHERE patient_id = ?", Integer.class, id));
    }

    @Test void unknownEmailAndWrongPasswordShareResponseAndPendingOnlyRevealedAfterCorrectPassword() throws Exception {
        account("pending@example.com", false);
        String expected = null;
        for (String email : new String[]{"missing@example.com", "pending@example.com"}) {
            String actual = mvc.perform(post("/api/auth/login").contentType("application/json").content(body(email, "incorrecta")))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"))
                .andReturn().getResponse().getContentAsString();
            if (expected == null) expected = actual; else assertEquals(expected, actual);
        }
        mvc.perform(post("/api/auth/login").contentType("application/json").content(body("pending@example.com", PASSWORD)))
            .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("EMAIL_NOT_VERIFIED"));
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM patient_sessions", Integer.class));
    }

    @Test void validatesMissingMalformedAndOverLimitFields() throws Exception {
        mvc.perform(post("/api/auth/login").contentType("application/json").content("{}"))
            .andExpect(status().isBadRequest()).andExpect(jsonPath("$.fieldErrors.email").exists())
            .andExpect(jsonPath("$.fieldErrors.password").exists());
        for (String email : new String[]{"wrong", "a".repeat(250) + "@example.com"})
            mvc.perform(post("/api/auth/login").contentType("application/json").content(body(email, PASSWORD)))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.fieldErrors.email").exists());
        mvc.perform(post("/api/auth/login").contentType("application/json").content(body("ana@example.com", "p".repeat(129))))
            .andExpect(status().isBadRequest()).andExpect(jsonPath("$.fieldErrors.password").exists());
        mvc.perform(post("/api/auth/login").contentType("application/json").content("null"))
            .andExpect(status().isBadRequest());
    }

    @Test void upgradesLegacyHashOnlyForVerifiedSuccessfulLogin() {
        long id = account("ana@example.com", true);
        String old = Pbkdf2PasswordEncoder.defaultsForSpringSecurity_v5_8().encode(PASSWORD);
        jdbc.update("UPDATE patient_accounts SET password_hash = ? WHERE patient_id = ?", old, id);
        login.login(new LoginCredentials("ana@example.com", PASSWORD));
        String upgraded = jdbc.queryForObject("SELECT password_hash FROM patient_accounts WHERE patient_id = ?", String.class, id);
        assertTrue(upgraded.startsWith("{pbkdf2-sha256-600k}"));
        assertTrue(encoder.matches(PASSWORD, upgraded));
        long pending = account("pending@example.com", false);
        jdbc.update("UPDATE patient_accounts SET password_hash = ? WHERE patient_id = ?", old, pending);
        assertThrows(RegistrationException.class, () -> login.login(new LoginCredentials("pending@example.com", PASSWORD)));
        assertEquals(old, jdbc.queryForObject("SELECT password_hash FROM patient_accounts WHERE patient_id = ?", String.class, pending));
    }

    @Test void sessionExpiresAtThirtyDaysAndDoesNotExtendAfterUse() throws Exception {
        account("ana@example.com", true); String auth = bearer("ana@example.com");
        when(clock.instant()).thenReturn(NOW.plus(Duration.ofDays(29)));
        mvc.perform(get("/api/auth/me").header("Authorization", auth)).andExpect(status().isOk());
        when(clock.instant()).thenReturn(NOW.plus(Duration.ofDays(30)));
        mvc.perform(get("/api/auth/me").header("Authorization", auth)).andExpect(status().isUnauthorized())
            .andExpect(jsonPath("$.code").value("SESSION_EXPIRED"));
        mvc.perform(get("/api/periods").header("Authorization", auth)).andExpect(status().isUnauthorized());
        assertEquals(NOW.plus(Duration.ofDays(30)), jdbc.queryForObject("SELECT expires_at FROM patient_sessions", java.time.OffsetDateTime.class).toInstant());
    }

    @Test void rejectsUnauthenticatedClinicalOperationsAndMalformedTokens() throws Exception {
        for (String path : new String[]{"/api/periods", "/api/symptoms", "/api/auth/me"}) {
            mvc.perform(get(path)).andExpect(status().isUnauthorized()).andExpect(header().string("Cache-Control", "no-store"));
            mvc.perform(get(path).header("Authorization", "Bearer invalid")).andExpect(status().isUnauthorized());
        }
        mvc.perform(post("/api/periods").contentType("application/json").content("{\"startDate\":\"2026-10-10\"}"))
            .andExpect(status().isUnauthorized());
        mvc.perform(patch("/api/periods/1").contentType("application/json").content("{\"endDate\":\"2026-10-10\"}"))
            .andExpect(status().isUnauthorized());
        mvc.perform(post("/api/symptoms").contentType("application/json").content("{\"date\":\"2026-10-10\",\"symptom\":\"Fatiga\"}"))
            .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/health")).andExpect(status().isOk());
    }

    @Test void isolatesAllClinicalReadsWritesAndUpdatesBetweenPatientsAndPreservesDemo() throws Exception {
        long first = account("first@example.com", true), second = account("second@example.com", true);
        String one = bearer("first@example.com"), two = bearer("second@example.com");
        var saved = mvc.perform(post("/api/periods").header("Authorization", one).contentType("application/json")
            .content("{\"startDate\":\"2026-10-10\",\"patientId\":" + second + "}"))
            .andExpect(status().isCreated()).andExpect(jsonPath("$.patientId").value(first)).andReturn().getResponse();
        long period = json.readTree(saved.getContentAsString()).get("id").asLong();
        mvc.perform(post("/api/symptoms").header("Authorization", one).contentType("application/json")
            .content("{\"date\":\"2026-10-10\",\"symptom\":\"Fatiga\",\"patientId\":" + second + "}"))
            .andExpect(status().isCreated()).andExpect(jsonPath("$.patientId").value(first));
        mvc.perform(get("/api/periods").header("Authorization", two)).andExpect(status().isOk()).andExpect(jsonPath("$").isEmpty());
        mvc.perform(get("/api/symptoms").header("Authorization", two)).andExpect(status().isOk()).andExpect(jsonPath("$").isEmpty());
        mvc.perform(get("/api/symptoms").param("date", "2026-10-10").header("Authorization", one))
            .andExpect(status().isOk()).andExpect(jsonPath("$[0].symptom").value("Fatiga"));
        mvc.perform(patch("/api/periods/" + period).header("Authorization", two).contentType("application/json")
            .content("{\"endDate\":\"2026-10-16\"}")) .andExpect(status().isNotFound());
        mvc.perform(patch("/api/periods/" + period).header("Authorization", one).contentType("application/json")
            .content("{\"endDate\":\"2026-10-16\"}")) .andExpect(status().isOk()).andExpect(jsonPath("$.durationDays").value(7));
        mvc.perform(get("/api/periods").header("Authorization", one)).andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(1));
        assertEquals("Paciente", jdbc.queryForObject("SELECT first_name FROM patients WHERE id = 1", String.class));
    }

    @Test void corsPreflightAllowsBearerAndInvalidSessionResponseIsReadableOnWeb() throws Exception {
        mvc.perform(options("/api/periods").header("Origin", "http://localhost:54321")
            .header("Access-Control-Request-Method", "GET").header("Access-Control-Request-Headers", "authorization"))
            .andExpect(status().isOk()).andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:54321"));
        mvc.perform(get("/api/periods").header("Origin", "http://localhost:54321"))
            .andExpect(status().isUnauthorized()).andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:54321"));
    }

    @Test void migrationKeepsExistingAccountsAndClinicalRecords() {
        String schema = "login_migration";
        Flyway.configure().dataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword())
            .schemas(schema).defaultSchema(schema).target("6").load().migrate();
        jdbc.update("INSERT INTO " + schema + ".patient_accounts (patient_id, email, password_hash) VALUES (1, 'demo@example.com', 'legacy')");
        int count = jdbc.queryForObject("SELECT count(*) FROM " + schema + ".menstrual_periods", Integer.class);
        Flyway.configure().dataSource(postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword())
            .schemas(schema).defaultSchema(schema).load().migrate();
        assertEquals(count, jdbc.queryForObject("SELECT count(*) FROM " + schema + ".menstrual_periods", Integer.class));
        assertEquals("legacy", jdbc.queryForObject("SELECT password_hash FROM " + schema + ".patient_accounts", String.class));
        assertEquals(0, jdbc.queryForObject("SELECT count(*) FROM " + schema + ".patient_sessions", Integer.class));
    }
}
