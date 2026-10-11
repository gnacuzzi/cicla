package ar.edu.itba.cicla.period;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.time.temporal.ChronoUnit;

import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PeriodControllerTest {

    @org.junit.jupiter.api.BeforeEach
    void authenticatePatient() {
        var patient = new ar.edu.itba.cicla.auth.SessionPatient(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new ar.edu.itba.cicla.auth.PatientIdentity(patient, java.time.Instant.now().plusSeconds(3600));
        org.springframework.security.core.context.SecurityContextHolder.getContext().setAuthentication(
            org.springframework.security.authentication.UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
    }
    @org.junit.jupiter.api.AfterEach
    void clearIdentity() { org.springframework.security.core.context.SecurityContextHolder.clearContext(); }

    @Test
    void listsPeriodsForAuthenticatedPatient() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public List<PeriodResponse> findByPatientId(long patientId) {
                assertEquals(1L, patientId);
                return List.of(new PeriodResponse(7L, patientId, "2026-10-07", 5));
            }
        };
        mockMvc(repository).perform(get("/api/periods"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(7))
                .andExpect(jsonPath("$[0].patientId").value(1))
                .andExpect(jsonPath("$[0].startDate").value("2026-10-07"))
                .andExpect(jsonPath("$[0].durationDays").value(5))
                .andExpect(jsonPath("$[0].endDate").value("2026-10-11"));
    }

    @Test
    void listsEmptyHistory() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public List<PeriodResponse> findByPatientId(long patientId) {
                return List.of();
            }
        };
        mockMvc(repository).perform(get("/api/periods"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$").isEmpty());
    }

    @Test
    void createsPeriodForAuthenticatedPatient() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public PeriodResponse create(long patientId, LocalDate startDate, int durationDays) {
                assertEquals(5, durationDays);
                return new PeriodResponse(7L, patientId, startDate.toString(), durationDays);
            }
        };
        MockMvc mockMvc = mockMvc(repository);

        mockMvc.perform(post("/api/periods")
                        .contentType("application/json")
                        .content("{\"startDate\":\"2026-10-07\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.patientId").value(1))
                .andExpect(jsonPath("$.startDate").value("2026-10-07"))
                .andExpect(jsonPath("$.durationDays").value(5))
                .andExpect(jsonPath("$.endDate").value("2026-10-11"));
    }

    @Test
    void returnsBadRequestWhenStartDateIsMissing() throws Exception {
        MockMvc mockMvc = mockMvc(new PeriodRepository(null));

        mockMvc.perform(post("/api/periods")
                        .contentType("application/json")
                        .content("{}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void updatesInclusiveDurationAcrossYearBoundaryAndCanShortenAgain() throws Exception {
        MockMvc mvc = mockMvc(editableRepository());
        for (String[] example : new String[][]{{"2027-01-03", "5"}, {"2027-01-05", "7"}, {"2026-12-30", "1"}}) {
            mvc.perform(patch("/api/periods/7").contentType("application/json")
                            .content("{\"endDate\":\"" + example[0] + "\"}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value(7))
                    .andExpect(jsonPath("$.startDate").value("2026-12-30"))
                    .andExpect(jsonPath("$.durationDays").value(Integer.parseInt(example[1])))
                    .andExpect(jsonPath("$.endDate").value(example[0]));
        }
    }

    @Test
    void rejectsMissingOrEarlierEndDate() throws Exception {
        MockMvc mvc = mockMvc(editableRepository());
        for (String body : new String[]{"{}", "{\"endDate\":\"2026-12-29\"}"}) {
            mvc.perform(patch("/api/periods/7").contentType("application/json").content(body))
                    .andExpect(status().isBadRequest());
        }
    }

    @Test
    void returnsNotFoundForUnknownPeriod() throws Exception {
        mockMvc(editableRepository()).perform(patch("/api/periods/99")
                        .contentType("application/json").content("{\"endDate\":\"2027-01-03\"}"))
                .andExpect(status().isNotFound());
    }

    private PeriodRepository editableRepository() {
        return new PeriodRepository(null) {
            @Override
            public Optional<PeriodResponse> updateEnd(long patientId, long id, LocalDate endDate) {
                assertEquals(1L, patientId);
                if (id != 7) return Optional.empty();
                LocalDate start = LocalDate.of(2026, 12, 30);
                if (endDate.isBefore(start)) throw new IllegalArgumentException();
                return Optional.of(new PeriodResponse(id, patientId, start.toString(),
                        (int) ChronoUnit.DAYS.between(start, endDate) + 1));
            }
        };
    }

    private MockMvc mockMvc(PeriodRepository repository) {
        return MockMvcBuilders
                .standaloneSetup(new PeriodController(new PeriodService(repository)))
                .build();
    }
}
