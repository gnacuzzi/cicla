package ar.edu.itba.cicla.webapp.contraception;

import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.contraception.*;
import java.time.Instant;
import java.util.*;
import org.junit.jupiter.api.*;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class ContraceptiveControllerTest {
    private ContraceptiveService service;
    private MockMvc mvc;
    private final ContraceptiveMethod pill = new ContraceptiveMethod("PILL", "Pastillas", 1, true);
    private final Instant selected = Instant.parse("2026-10-21T12:00:00Z");

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        SecurityContextHolder.getContext().setAuthentication(UsernamePasswordAuthenticationToken.authenticated(
                new PatientIdentity(patient, selected.plusSeconds(3600)), null, List.of()));
        service = mock(ContraceptiveService.class);
        mvc = MockMvcBuilders.standaloneSetup(new ContraceptiveController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .build();
    }

    @AfterEach
    void clearIdentity() { SecurityContextHolder.clearContext(); }

    @Test
    void cataloguePreservesServiceOrder() throws Exception {
        when(service.methods()).thenReturn(List.of(pill, new ContraceptiveMethod("NONE", "Sin método anticonceptivo", 8, true)));
        mvc.perform(get("/api/contraception/methods")).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2)).andExpect(jsonPath("$[0].code").value("PILL"))
                .andExpect(jsonPath("$[1].displayName").value("Sin método anticonceptivo"));
    }

    @Test
    void readsUseSessionIdentityAndPreserveHistoricalMetadata() throws Exception {
        var current = new ContraceptiveSelection(4, 1, pill, "Marca A", selected, null);
        var previous = new ContraceptiveSelection(3, 1,
                new ContraceptiveMethod("RETIRED", "Anterior", 9, false), null, selected.minusSeconds(30), selected);
        when(service.current(1)).thenReturn(Optional.of(current));
        when(service.history(1)).thenReturn(List.of(current, previous));
        mvc.perform(get("/api/contraception/current").param("patientId", "999"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.id").value(4))
                .andExpect(jsonPath("$.patientId").value(1)).andExpect(jsonPath("$.methodName").value("Marca A"))
                .andExpect(jsonPath("$.selectedAt").value(selected.toString())).andExpect(jsonPath("$.current").value(true))
                .andExpect(jsonPath("$.endedAt").value(org.hamcrest.Matchers.nullValue()));
        mvc.perform(get("/api/contraception/history").param("patientId", "999"))
                .andExpect(status().isOk()).andExpect(jsonPath("$[1].methodActive").value(false))
                .andExpect(jsonPath("$[1].current").value(false)).andExpect(jsonPath("$[1].endedAt").value(selected.toString()));
        verify(service).current(1);
        verify(service).history(1);
        verifyNoMoreInteractions(service);
    }

    @Test
    void noSelectionIsDistinctFromExplicitNone() throws Exception {
        when(service.current(1)).thenReturn(Optional.empty());
        when(service.history(1)).thenReturn(List.of());
        mvc.perform(get("/api/contraception/current")).andExpect(status().isNoContent()).andExpect(content().string(""));
        mvc.perform(get("/api/contraception/history")).andExpect(status().isOk()).andExpect(content().json("[]"));
    }

    @Test
    void selectionDelegatesValidationAndIgnoresClientIdentityAndTimestamps() throws Exception {
        when(service.select(1, " pill ", " Marca A ")).thenReturn(Optional.of(
                new ContraceptiveSelection(4, 1, pill, "Marca A", selected, null)));
        mvc.perform(put("/api/contraception/current").contentType("application/json").content("""
                {"methodCode":" pill ","methodName":" Marca A ","patientId":999,"id":999,"selectedAt":"2099-01-01"}
                """))
                .andExpect(status().isOk()).andExpect(jsonPath("$.id").value(4)).andExpect(jsonPath("$.patientId").value(1));
        verify(service).select(1, " pill ", " Marca A ");
        verifyNoMoreInteractions(service);
    }

    @Test
    void validationReturnsFieldErrors() throws Exception {
        mvc.perform(put("/api/contraception/current").contentType("application/json").content("{}"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.fieldErrors.methodCode").value("Elegí un método anticonceptivo."));
        verifyNoInteractions(service);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "null", "[]", "{", "{\"methodCode\":{}}"})
    void malformedBodiesDoNotReachService(String body) throws Exception {
        mvc.perform(put("/api/contraception/current").contentType("application/json").content(body))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        verifyNoInteractions(service);
    }

    @Test
    void unavailableSelectionReturnsRecoverable404() throws Exception {
        when(service.select(1, "PILL", null)).thenReturn(Optional.empty());
        mvc.perform(put("/api/contraception/current").contentType("application/json").content("{\"methodCode\":\"PILL\"}"))
                .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("SELECTION_UNAVAILABLE"));
    }
}
