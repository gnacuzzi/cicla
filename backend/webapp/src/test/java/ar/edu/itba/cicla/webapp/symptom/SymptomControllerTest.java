package ar.edu.itba.cicla.webapp.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import ar.edu.itba.cicla.services.symptom.SymptomServiceImpl;

import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.fail;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class SymptomControllerTest {
    @org.junit.jupiter.api.BeforeEach
    void authenticatePatient() {
        var patient = new ar.edu.itba.cicla.model.auth.PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new ar.edu.itba.cicla.model.auth.PatientIdentity(patient, java.time.Instant.now().plusSeconds(3600));
        org.springframework.security.core.context.SecurityContextHolder.getContext().setAuthentication(
            org.springframework.security.authentication.UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
    }
    @org.junit.jupiter.api.AfterEach
    void clearIdentity() { org.springframework.security.core.context.SecurityContextHolder.clearContext(); }

    @Test
    void savesSymptomWithSelectedDateAndNormalizesWhitespace() throws Exception {
        SymptomDao repository = new StubSymptomDao() {
            @Override
            public SymptomRecord create(long patientId, LocalDate date, String symptom) {
                assertEquals(1L, patientId);
                assertEquals(LocalDate.of(2024, 2, 29), date);
                assertEquals("Dolor de cabeza", symptom);
                return new SymptomRecord(9L, patientId, date, symptom);
            }
        };
        mvc(repository).perform(post("/api/symptoms").contentType("application/json")
                .content("{\"date\":\"2024-02-29\",\"symptom\":\"  Dolor de cabeza  \"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(9))
                .andExpect(jsonPath("$.patientId").value(1))
                .andExpect(jsonPath("$.date").value("2024-02-29"))
                .andExpect(jsonPath("$.symptom").value("Dolor de cabeza"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"{}", "null", "{\"date\":\"2026-10-08\"}",
            "{\"symptom\":\"Dolor\"}", "{\"date\":\"2026-10-08\",\"symptom\":\"  \"}",
            "{\"date\":\"not-a-date\",\"symptom\":\"Dolor\"}"})
    void rejectsIncompleteOrInvalidRequestsWithoutSaving(String json) throws Exception {
        mvc(noWrites()).perform(post("/api/symptoms").contentType("application/json").content(json))
                .andExpect(status().isBadRequest());
    }

    @Test
    void rejectsSymptomsLongerThan100Characters() throws Exception {
        mvc(noWrites()).perform(post("/api/symptoms").contentType("application/json")
                .content("{\"date\":\"2026-10-08\",\"symptom\":\"" + "a".repeat(101) + "\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void filtersHistoryByPatientAndDate() throws Exception {
        SymptomDao repository = new StubSymptomDao() {
            @Override
            public List<SymptomRecord> findByPatientId(long patientId, LocalDate date) {
                assertEquals(1L, patientId);
                assertEquals(LocalDate.of(2026, 10, 8), date);
                return List.of(new SymptomRecord(9L, patientId, date, "Cansancio"));
            }
        };
        mvc(repository).perform(get("/api/symptoms").param("date", "2026-10-08"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].symptom").value("Cansancio"));
    }

    @Test
    void returnsEmptyHistoryAndAcceptsUnfilteredHistory() throws Exception {
        SymptomDao repository = new StubSymptomDao() {
            @Override
            public List<SymptomRecord> findByPatientId(long patientId, LocalDate date) {
                assertEquals(1L, patientId);
                assertEquals(null, date);
                return List.of();
            }
        };
        mvc(repository).perform(get("/api/symptoms"))
                .andExpect(status().isOk()).andExpect(jsonPath("$").isEmpty());
        mvc(repository).perform(get("/api/symptoms").param("date", "bad"))
                .andExpect(status().isBadRequest());
    }

    private SymptomDao noWrites() {
        return new StubSymptomDao() {
            @Override
            public SymptomRecord create(long patientId, LocalDate date, String symptom) {
                fail("Invalid request must not be persisted");
                return null;
            }
        };
    }

    private MockMvc mvc(SymptomDao repository) {
        return MockMvcBuilders.standaloneSetup(new SymptomController(new SymptomServiceImpl(repository)))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .build();
    }
    private static class StubSymptomDao implements SymptomDao {
        @Override public List<SymptomRecord> findForPeriods(long patientId, List<Long> periodIds) {
            throw new UnsupportedOperationException();
        }
        @Override public List<SymptomRecord> findInRange(long patientId, LocalDate startDate, LocalDate endDate) {
            return List.of();
        }
        @Override public void lockPatient(long patientId) {}
        @Override public java.util.Optional<SymptomRecord> findById(long patientId, long id) {
            return java.util.Optional.empty();
        }
        @Override public java.util.Optional<SymptomRecord> update(long patientId, long id, String symptom) {
            throw new UnsupportedOperationException();
        }
        @Override public boolean delete(long patientId, long id) {
            throw new UnsupportedOperationException();
        }
        @Override public List<SymptomRecord> findByPatientId(long patientId, LocalDate date) {
            return List.of();
        }
        @Override public SymptomRecord create(long patientId, LocalDate date, String symptom) {
            throw new UnsupportedOperationException();
        }
    }
}
