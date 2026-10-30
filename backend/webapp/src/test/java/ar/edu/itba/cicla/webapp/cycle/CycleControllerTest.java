package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.interfaces.cycle.CycleService;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import ar.edu.itba.cicla.model.cycle.CycleSymptoms;
import ar.edu.itba.cicla.model.cycle.CyclePhase;
import ar.edu.itba.cicla.model.cycle.CycleSummary;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.util.Optional;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class CycleControllerTest {
    private CycleService service;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        service = mock(CycleService.class);
        mvc = MockMvcBuilders.standaloneSetup(new CycleController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .build();
    }

    @AfterEach
    void clearIdentity() { SecurityContextHolder.clearContext(); }

    @Test
    void delegatesToServiceWithAuthenticatedPatientAndReturnsIsoDatesInServiceOrder() throws Exception {
        when(service.recentCompleted(1L)).thenReturn(List.of(
                new MenstrualCycle(LocalDate.of(2026, 9, 1), LocalDate.of(2026, 9, 30)),
                new MenstrualCycle(LocalDate.of(2026, 8, 1), LocalDate.of(2026, 8, 31)),
                new MenstrualCycle(LocalDate.of(2026, 7, 1), LocalDate.of(2026, 7, 31))));
        mvc.perform(get("/api/cycles/recent").param("patientId", "999").param("limit", "100"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(3))
                .andExpect(jsonPath("$[0].startDate").value("2026-09-01"))
                .andExpect(jsonPath("$[0].endDate").value("2026-09-30"))
                .andExpect(jsonPath("$[1].startDate").value("2026-08-01"))
                .andExpect(jsonPath("$[2].startDate").value("2026-07-01"));
        verify(service).recentCompleted(1L);
        verifyNoMoreInteractions(service);
    }

    @Test
    void emptyHistoryReturns200AndAnEmptyArray() throws Exception {
        when(service.recentCompleted(1L)).thenReturn(List.of());
        mvc.perform(get("/api/cycles/recent")).andExpect(status().isOk()).andExpect(content().json("[]"));
    }

    @Test
    void fewerThanThreeCyclesAreReturnedAsAvailable() throws Exception {
        when(service.recentCompleted(1L)).thenReturn(List.of(
                new MenstrualCycle(LocalDate.of(2026, 9, 1), LocalDate.of(2026, 9, 30))));
        mvc.perform(get("/api/cycles/recent")).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].startDate").value("2026-09-01"));
    }

    @Test
    void summaryDelegatesToAuthenticatedPatientAndReturnsCalculatedFields() throws Exception {
        when(service.summary(1L)).thenReturn(new CycleSummary(CyclePhase.MENSTRUATION,
                LocalDate.of(2026, 10, 20), LocalDate.of(2026, 10, 24), 2, 29, 28));

        mvc.perform(get("/api/cycles/summary").param("patientId", "999"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.phase").value("MENSTRUATION"))
                .andExpect(jsonPath("$.currentCycleStartDate").value("2026-10-20"))
                .andExpect(jsonPath("$.currentPeriodEndDate").value("2026-10-24"))
                .andExpect(jsonPath("$.currentCycleDay").value(2))
                .andExpect(jsonPath("$.averageCycleDays").value(29))
                .andExpect(jsonPath("$.lastCycleDays").value(28));
        verify(service).summary(1L);
        verifyNoMoreInteractions(service);
    }

    @Test
    void emptySummaryUsesExplicitNoDataPhaseAndNullValues() throws Exception {
        when(service.summary(1L)).thenReturn(new CycleSummary(CyclePhase.NO_DATA,
                null, null, null, null, null));

        mvc.perform(get("/api/cycles/summary"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.phase").value("NO_DATA"))
                .andExpect(jsonPath("$.currentCycleStartDate").value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.averageCycleDays").value(org.hamcrest.Matchers.nullValue()));
    }
    @Test
    void summaryDelegatesStartAndAuthenticatedIdentityWithoutTrustingAnEndDate() throws Exception {
        var start = LocalDate.of(2026, 9, 1);
        var end = LocalDate.of(2026, 9, 30);
        when(service.symptoms(1L, start)).thenReturn(Optional.of(new CycleSymptoms(start, end, end,
                List.of(new SymptomRecord(9, 1, start, "Cansancio")), List.of(new SymptomFrequency("Cansancio", 1)))));
        mvc.perform(get("/api/cycles/2026-09-01/symptoms").param("patientId", "999").param("endDate", "2099-01-01"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.startDate").value("2026-09-01"))
                .andExpect(jsonPath("$.endDate").value("2026-09-30"))
                .andExpect(jsonPath("$.throughDate").value("2026-09-30"))
                .andExpect(jsonPath("$.symptoms[0].id").value(9))
                .andExpect(jsonPath("$.frequencies[0].symptom").value("Cansancio"))
                .andExpect(jsonPath("$.frequencies[0].days").value(1));
        verify(service).symptoms(1L, start);
        verifyNoMoreInteractions(service);
    }

    @Test
    void currentSummaryHasNoFinishDateAndUnknownCyclesReturn404() throws Exception {
        var start = LocalDate.of(2026, 10, 1);
        when(service.symptoms(1L, start)).thenReturn(Optional.of(new CycleSymptoms(start, null,
                LocalDate.of(2026, 10, 21), List.of(), List.of())));
        mvc.perform(get("/api/cycles/2026-10-01/symptoms"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.endDate").value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.symptoms").isEmpty())
                .andExpect(jsonPath("$.frequencies").isEmpty());
        mvc.perform(get("/api/cycles/2026-09-01/symptoms")).andExpect(status().isNotFound())
                .andExpect(content().contentTypeCompatibleWith("application/json"))
                .andExpect(jsonPath("$.code").value("CYCLE_NOT_FOUND"))
                .andExpect(jsonPath("$.fieldErrors").isEmpty());
    }

    @Test
    void malformedCycleStartReturns400WithoutCallingTheService() throws Exception {
        mvc.perform(get("/api/cycles/2026-02-30/symptoms")).andExpect(status().isBadRequest());
        verifyNoInteractions(service);
    }
}
