package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.interfaces.cycle.CycleService;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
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
        mvc = MockMvcBuilders.standaloneSetup(new CycleController(service)).build();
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
}
