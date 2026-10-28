package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.model.auth.RegistrationData;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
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

@SpringBootTest
@AutoConfigureMockMvc
@Testcontainers
class CycleControllerIntegrationTest {
    @Container
    static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");

    @DynamicPropertySource
    static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.datasource.username", postgres::getUsername);
        registry.add("spring.datasource.password", postgres::getPassword);
    }

    @Autowired RegistrationService registration;
    @Autowired LoginService login;
    @Autowired PeriodService periods;
    @Autowired SymptomService symptoms;
    @Autowired JdbcTemplate jdbc;
    @Autowired MockMvc mvc;
    @MockitoBean Clock clock;
    private static final Instant NOW = Instant.parse("2026-10-21T15:00:00Z");
    private static final String PASSWORD = "Luna sobre el rio 42!";

    @BeforeEach
    void fixToday() {
        when(clock.instant()).thenReturn(NOW);
        when(clock.millis()).thenReturn(NOW.toEpochMilli());
        when(clock.getZone()).thenReturn(ZoneId.of("America/Argentina/Buenos_Aires"));
    }

    private long account(String email) {
        long id = registration.register(new RegistrationData("Ana", "Pérez", email,
                LocalDate.of(2000, 3, 15), PASSWORD)).id();
        jdbc.update("UPDATE patient_accounts SET email_verified_at = CURRENT_TIMESTAMP WHERE patient_id = ?", id);
        return id;
    }

    private String bearer(String email) {
        return "Bearer " + login.login(new LoginCredentials(email, PASSWORD)).accessToken();
    }

    private void starts(long patientId, String... dates) {
        for (String date : dates) periods.create(patientId, LocalDate.parse(date));
    }

    @Test
    void returnsTheLastThreeClosedRangesWithoutChangingSavedDataOrSession() throws Exception {
        String email = "recent-cycles@example.com";
        long patient = account(email);
        starts(patient, "2026-06-01", "2026-07-01", "2026-08-01", "2026-09-01", "2026-10-01");
        // Legacy/future data can exist in storage; summaries must still ignore it.
        jdbc.update("INSERT INTO menstrual_periods (patient_id, start_date, duration_days) VALUES (?, ?, ?)",
                patient, LocalDate.of(2026, 10, 22), 5);
        String auth = bearer(email);
        var saved = periods.list(patient);
        mvc.perform(get("/api/cycles/recent").header("Authorization", auth))
                .andExpect(status().isOk())
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(jsonPath("$.length()").value(3))
                .andExpect(jsonPath("$[0].startDate").value("2026-09-01"))
                .andExpect(jsonPath("$[0].endDate").value("2026-09-30"))
                .andExpect(jsonPath("$[1].startDate").value("2026-08-01"))
                .andExpect(jsonPath("$[1].endDate").value("2026-08-31"))
                .andExpect(jsonPath("$[2].startDate").value("2026-07-01"))
                .andExpect(jsonPath("$[2].endDate").value("2026-07-31"));
        assertEquals(saved, periods.list(patient));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM patient_sessions WHERE patient_id = ?", Integer.class, patient));
        mvc.perform(get("/api/auth/me").header("Authorization", auth)).andExpect(status().isOk());
    }

    @Test
    void returnsZeroOneOrTwoCyclesWhenHistoryIsInsufficientForThree() throws Exception {
        for (int count = 0; count <= 3; count++) {
            String email = "few-cycles-" + count + "@example.com";
            long patient = account(email);
            for (int month = 1; month <= count; month++) {
                periods.create(patient, LocalDate.of(2026, month, 1));
            }
            mvc.perform(get("/api/cycles/recent").header("Authorization", bearer(email)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(Math.max(0, count - 1)));
        }
    }

    @Test
    void onlyUsesAuthenticatedPatientsHistoryAndRejectsMissingOrInvalidSessions() throws Exception {
        long owner = account("cycle-owner@example.com");
        long other = account("cycle-other@example.com");
        starts(owner, "2026-07-01", "2026-08-01", "2026-09-01", "2026-10-01");
        starts(other, "2026-01-01", "2026-02-01");
        mvc.perform(get("/api/cycles/recent").header("Authorization", bearer("cycle-other@example.com"))
                        .param("patientId", Long.toString(owner)).param("limit", "100"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].startDate").value("2026-01-01"))
                .andExpect(jsonPath("$[0].endDate").value("2026-01-31"));
        mvc.perform(get("/api/cycles/recent")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/cycles/recent").header("Authorization", "Bearer invalid"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void reflectsPeriodCorrectionsAndDeletionsInsteadOfKeepingStaleCycleDates() throws Exception {
        String email = "corrected-cycles@example.com";
        long patient = account(email);
        periods.create(patient, LocalDate.of(2026, 1, 1));
        var february = periods.create(patient, LocalDate.of(2026, 2, 1));
        var march = periods.create(patient, LocalDate.of(2026, 3, 1));
        periods.create(patient, LocalDate.of(2026, 4, 1));
        String auth = bearer(email);
        mvc.perform(get("/api/cycles/recent").header("Authorization", auth))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(3));
        periods.update(patient, february.id(), LocalDate.of(2026, 2, 5), null).orElseThrow();
        mvc.perform(get("/api/cycles/recent").header("Authorization", auth))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[1].startDate").value("2026-02-05"))
                .andExpect(jsonPath("$[2].endDate").value("2026-02-04"));
        assertTrue(periods.delete(patient, march.id()));
        mvc.perform(get("/api/cycles/recent").header("Authorization", auth))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].startDate").value("2026-02-05"))
                .andExpect(jsonPath("$[0].endDate").value("2026-03-31"))
                .andExpect(jsonPath("$[1].startDate").value("2026-01-01"))
                .andExpect(jsonPath("$[1].endDate").value("2026-02-04"));
        mvc.perform(get("/api/auth/me").header("Authorization", auth)).andExpect(status().isOk());
    }
    @Test
    void symptomSummaryIsPatientScopedAndDoesNotMixAdjacentCycles() throws Exception {
        String email = "cycle-symptoms@example.com";
        long patient = account(email);
        starts(patient, "2026-09-28", "2026-10-19");
        jdbc.update("INSERT INTO menstrual_periods (patient_id, start_date, duration_days) VALUES (?, ?, ?)",
                patient, LocalDate.of(2026, 10, 25), 5);
        symptoms.create(patient, LocalDate.of(2026, 9, 27), "Fuera del ciclo");
        symptoms.create(patient, LocalDate.of(2026, 9, 28), "Cansancio");
        symptoms.create(patient, LocalDate.of(2026, 9, 29), "cansancio");
        symptoms.create(patient, LocalDate.of(2026, 10, 18), " CANSANCIO ");
        symptoms.create(patient, LocalDate.of(2026, 9, 30), "Dolor de cabeza");
        symptoms.create(patient, LocalDate.of(2026, 10, 19), "Otro ciclo");
        symptoms.create(patient, LocalDate.of(2026, 10, 22), "Registro futuro");
        jdbc.update("INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (?, ?, ?)",
                patient, LocalDate.of(2026, 9, 28), "  cansancio  ");
        long other = account("cycle-symptoms-other@example.com");
        starts(other, "2026-09-15", "2026-09-28");
        symptoms.create(other, LocalDate.of(2026, 9, 28), "Solo otra paciente");
        String auth = bearer(email);
        mvc.perform(get("/api/cycles/2026-09-28/symptoms").header("Authorization", auth))
                .andExpect(status().isOk())
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(jsonPath("$.endDate").value("2026-10-18"))
                .andExpect(jsonPath("$.symptoms.length()").value(5))
                .andExpect(jsonPath("$.frequencies.length()").value(2))
                .andExpect(jsonPath("$.frequencies[0].symptom").value("CANSANCIO"))
                .andExpect(jsonPath("$.frequencies[0].days").value(3))
                .andExpect(jsonPath("$.frequencies[1].days").value(1));
        mvc.perform(get("/api/cycles/2026-10-19/symptoms").header("Authorization", auth))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.endDate").value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.throughDate").value("2026-10-21"))
                .andExpect(jsonPath("$.symptoms.length()").value(1))
                .andExpect(jsonPath("$.symptoms[0].symptom").value("Otro ciclo"));
        mvc.perform(get("/api/cycles/2026-09-15/symptoms").header("Authorization", auth)).andExpect(status().isNotFound());
        mvc.perform(get("/api/cycles/2026-10-25/symptoms").header("Authorization", auth)).andExpect(status().isNotFound());
        mvc.perform(get("/api/cycles/invalid/symptoms").header("Authorization", auth)).andExpect(status().isBadRequest());
        mvc.perform(get("/api/cycles/2026-09-28/symptoms")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/cycles/2026-09-28/symptoms").header("Authorization", "Bearer invalid"))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/auth/me").header("Authorization", auth)).andExpect(status().isOk());
        assertEquals(8, symptoms.list(patient, null).size());
    }

    @Test
    void summariesReflectSymptomMutationsAndChangesToCycleBoundaries() throws Exception {
        String email = "cycle-summary-refresh@example.com";
        long patient = account(email);
        starts(patient, "2026-09-01", "2026-10-01");
        var symptom = symptoms.create(patient, LocalDate.of(2026, 9, 30), "Cansancio");
        var following = periods.list(patient).stream().filter(period -> period.startDate().equals(LocalDate.of(2026, 10, 1)))
                .findFirst().orElseThrow();
        String auth = bearer(email);
        mvc.perform(get("/api/cycles/2026-09-01/symptoms").header("Authorization", auth))
                .andExpect(jsonPath("$.frequencies[0].symptom").value("Cansancio"));
        symptoms.update(patient, symptom.id(), "Dolor de cabeza");
        mvc.perform(get("/api/cycles/2026-09-01/symptoms").header("Authorization", auth))
                .andExpect(jsonPath("$.frequencies[0].symptom").value("Dolor de cabeza"));
        periods.update(patient, following.id(), LocalDate.of(2026, 9, 30), null).orElseThrow();
        mvc.perform(get("/api/cycles/2026-09-01/symptoms").header("Authorization", auth))
                .andExpect(jsonPath("$.endDate").value("2026-09-29"))
                .andExpect(jsonPath("$.symptoms").isEmpty())
                .andExpect(jsonPath("$.frequencies").isEmpty());
        mvc.perform(get("/api/cycles/2026-10-01/symptoms").header("Authorization", auth)).andExpect(status().isNotFound());
        mvc.perform(get("/api/cycles/2026-09-30/symptoms").header("Authorization", auth))
                .andExpect(jsonPath("$.frequencies[0].days").value(1));
        symptoms.delete(patient, symptom.id());
        mvc.perform(get("/api/cycles/2026-09-30/symptoms").header("Authorization", auth))
                .andExpect(jsonPath("$.frequencies").isEmpty());
        periods.delete(patient, following.id());
        mvc.perform(get("/api/cycles/2026-09-01/symptoms").header("Authorization", auth))
                .andExpect(jsonPath("$.endDate").value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.throughDate").value("2026-10-21"));
    }
}
