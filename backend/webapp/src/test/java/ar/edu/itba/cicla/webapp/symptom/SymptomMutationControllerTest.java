package ar.edu.itba.cicla.webapp.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class SymptomMutationControllerTest {
    private SymptomService service;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        service = mock(SymptomService.class);
        mvc = MockMvcBuilders.standaloneSetup(new SymptomController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .build();
    }

    @AfterEach
    void clearIdentity() { SecurityContextHolder.clearContext(); }

    @Test
    void patchDelegatesOnlyTheTextAndAuthenticatedIdentityAndReturnsSavedRecord() throws Exception {
        when(service.update(1L, 7L, "Cansancio"))
                .thenReturn(Optional.of(new SymptomRecord(7L, 1L, LocalDate.of(2026, 10, 8), "Cansancio")));
        mvc.perform(patch("/api/symptoms/7").contentType("application/json")
                        .content("{\"symptom\":\"Cansancio\",\"patientId\":999,\"date\":\"2027-01-01\",\"id\":999}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.patientId").value(1))
                .andExpect(jsonPath("$.date").value("2026-10-08"))
                .andExpect(jsonPath("$.symptom").value("Cansancio"));
        verify(service).update(1L, 7L, "Cansancio");
        verifyNoMoreInteractions(service);
    }

    @Test
    void patchReturnsNotFoundForMissingOrForeignRecord() throws Exception {
        when(service.update(1L, 7L, "Dolor")).thenReturn(Optional.empty());
        mvc.perform(patch("/api/symptoms/7").contentType("application/json")
                        .content("{\"symptom\":\"Dolor\"}"))
                .andExpect(status().isNotFound())
                .andExpect(content().contentTypeCompatibleWith("application/json"))
                .andExpect(jsonPath("$.code").value("SYMPTOM_NOT_FOUND"))
                .andExpect(jsonPath("$.fieldErrors").isEmpty());
    }

    @Test
    void validationErrorsFromServiceBecomeBadRequests() throws Exception {
        when(service.update(1L, 7L, null)).thenThrow(new IllegalArgumentException());
        mvc.perform(patch("/api/symptoms/7").contentType("application/json").content("{}"))
                .andExpect(status().isBadRequest());
    }

    @ParameterizedTest
    @ValueSource(strings = {"null", "{", "[]"})
    void malformedOrMissingRequestBodyIsRejected(String body) throws Exception {
        mvc.perform(patch("/api/symptoms/7").contentType("application/json").content(body))
                .andExpect(status().isBadRequest());
        verifyNoInteractions(service);
    }

    @Test
    void deleteReturnsNoContentOrNotFoundAndUsesAuthenticatedIdentity() throws Exception {
        when(service.delete(1L, 7L)).thenReturn(true);
        mvc.perform(delete("/api/symptoms/7").param("patientId", "999"))
                .andExpect(status().isNoContent()).andExpect(content().string(""));
        mvc.perform(delete("/api/symptoms/8")).andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("SYMPTOM_NOT_FOUND"));
        verify(service).delete(1L, 7L);
        verify(service).delete(1L, 8L);
        verifyNoMoreInteractions(service);
    }

    @Test
    void invalidIdentifiersDoNotReachService() throws Exception {
        mvc.perform(delete("/api/symptoms/not-an-id")).andExpect(status().isBadRequest());
        mvc.perform(patch("/api/symptoms/not-an-id").contentType("application/json")
                        .content("{\"symptom\":\"Dolor\"}"))
                .andExpect(status().isBadRequest());
        verifyNoInteractions(service);
    }
}
