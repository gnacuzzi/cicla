package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.services.period.PeriodServiceImpl;
import java.time.Instant;
import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class PeriodControllerTest {
    private PeriodDao dao;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        dao = mock(PeriodDao.class);
        var clock = Clock.fixed(Instant.parse("2030-01-01T12:00:00Z"), ZoneOffset.UTC);
        mvc = MockMvcBuilders.standaloneSetup(new PeriodController(new PeriodServiceImpl(dao, clock)))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .build();
    }

    @AfterEach
    void clearIdentity() { SecurityContextHolder.clearContext(); }

    @Test
    void listsPeriodsForAuthenticatedPatient() throws Exception {
        when(dao.findByPatientId(1L)).thenReturn(List.of(new MenstrualPeriod(7L, 1L, LocalDate.of(2026, 10, 7), 5)));
        mvc.perform(get("/api/periods"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(7))
                .andExpect(jsonPath("$[0].patientId").value(1))
                .andExpect(jsonPath("$[0].startDate").value("2026-10-07"))
                .andExpect(jsonPath("$[0].durationDays").value(5))
                .andExpect(jsonPath("$[0].endDate").value("2026-10-11"));
        verify(dao).findByPatientId(1L);
    }

    @Test
    void listsOnlyPeriodsOverlappingTheRequestedDates() throws Exception {
        when(dao.findByPatientId(1L)).thenReturn(List.of(
                new MenstrualPeriod(1L, 1L, LocalDate.of(2026, 8, 30), 5),
                new MenstrualPeriod(2L, 1L, LocalDate.of(2026, 9, 28), 5),
                new MenstrualPeriod(3L, 1L, LocalDate.of(2026, 10, 26), 5)));

        mvc.perform(get("/api/periods").param("from", "2026-10-01").param("to", "2026-10-26"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].id").value(2))
                .andExpect(jsonPath("$[1].id").value(3));
    }

    @Test
    void rejectsIncompleteOrReversedDates() throws Exception {
        mvc.perform(get("/api/periods").param("from", "2026-10-01"))
                .andExpect(status().isBadRequest());
        mvc.perform(get("/api/periods").param("to", "2026-10-01"))
                .andExpect(status().isBadRequest());
        mvc.perform(get("/api/periods").param("from", "2026-10-02").param("to", "2026-10-01"))
                .andExpect(status().isBadRequest());
        mvc.perform(get("/api/periods").param("from", "octubre").param("to", "2026-10-01"))
                .andExpect(status().isBadRequest());
        verify(dao, never()).findByPatientId(anyLong());
    }

    @Test
    void listsEmptyHistory() throws Exception {
        when(dao.findByPatientId(1L)).thenReturn(List.of());
        mvc.perform(get("/api/periods")).andExpect(status().isOk()).andExpect(jsonPath("$").isEmpty());
    }

    @Test
    void createsPeriodForAuthenticatedPatient() throws Exception {
        var start = LocalDate.of(2026, 10, 7);
        when(dao.create(1L, start, 5)).thenReturn(new MenstrualPeriod(7L, 1L, start, 5));
        mvc.perform(post("/api/periods").contentType("application/json").content("{\"startDate\":\"2026-10-07\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.patientId").value(1))
                .andExpect(jsonPath("$.startDate").value("2026-10-07"))
                .andExpect(jsonPath("$.durationDays").value(5))
                .andExpect(jsonPath("$.endDate").value("2026-10-11"));
    }

    @Test
    void returnsBadRequestWhenStartDateIsMissing() throws Exception {
        mvc.perform(post("/api/periods").contentType("application/json").content("{}"))
                .andExpect(status().isBadRequest());
        verifyNoInteractions(dao);
    }

    private void editablePeriod() {
        var start = LocalDate.of(2026, 12, 30);
        when(dao.findById(1L, 7L)).thenReturn(Optional.of(new MenstrualPeriod(7L, 1L, start, 5)));
        when(dao.updateDuration(eq(1L), eq(7L), anyInt())).thenAnswer(invocation ->
                Optional.of(new MenstrualPeriod(7L, 1L, start, invocation.getArgument(2))));
    }

    @Test
    void updatesInclusiveDurationAcrossYearBoundaryAndCanShortenAgain() throws Exception {
        editablePeriod();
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
        editablePeriod();
        for (String body : new String[]{"{}", "{\"endDate\":\"2026-12-29\"}"}) {
            mvc.perform(patch("/api/periods/7").contentType("application/json").content(body))
                    .andExpect(status().isBadRequest());
        }
        verify(dao, never()).updateDuration(anyLong(), anyLong(), anyInt());
    }

    @Test
    void returnsNotFoundForUnknownPeriod() throws Exception {
        when(dao.findById(1L, 99L)).thenReturn(Optional.empty());
        mvc.perform(patch("/api/periods/99").contentType("application/json").content("{\"endDate\":\"2027-01-03\"}"))
                .andExpect(status().isNotFound())
                .andExpect(content().contentTypeCompatibleWith("application/json"))
                .andExpect(jsonPath("$.code").value("PERIOD_NOT_FOUND"))
                .andExpect(jsonPath("$.fieldErrors").isEmpty());
        verify(dao).findById(1L, 99L);
    }

    @Test
    void ignoresPatientIdInRequestAndUsesAuthenticatedIdentity() throws Exception {
        var start = LocalDate.of(2026, 10, 7);
        when(dao.create(1L, start, 5)).thenReturn(new MenstrualPeriod(7L, 1L, start, 5));
        mvc.perform(post("/api/periods").contentType("application/json")
                        .content("{\"patientId\":999,\"startDate\":\"2026-10-07\"}"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.patientId").value(1));
        verify(dao).lockPatient(1L);
        verify(dao).findByPatientId(1L);
        verify(dao).create(1L, start, 5);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void replacesTheCompleteHistoryWithOneRequest() throws Exception {
        var existing = new MenstrualPeriod(7L, 1L, LocalDate.of(2026, 10, 1), 5);
        var updated = new MenstrualPeriod(7L, 1L, LocalDate.of(2026, 10, 1), 8);
        when(dao.findByPatientId(1L)).thenReturn(List.of(existing)).thenReturn(List.of(updated));

        mvc.perform(put("/api/periods").contentType("application/json").content("""
                        {"periods":[{"startDate":"2026-10-01","endDate":"2026-10-08"}]}
                        """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(7))
                .andExpect(jsonPath("$[0].durationDays").value(8))
                .andExpect(jsonPath("$[0].endDate").value("2026-10-08"));

        verify(dao).lockPatient(1L);
        verify(dao).updateDates(1L, 7L, LocalDate.of(2026, 10, 1), 8);
    }
    @Test
    void correctsStartAndBothDatesWithoutChangingIdentity() throws Exception {
        editablePeriod();
        when(dao.updateDates(eq(1L), eq(7L), any(), anyInt())).thenAnswer(invocation ->
                Optional.of(new MenstrualPeriod(7L, 1L, invocation.getArgument(2), invocation.getArgument(3))));
        mvc.perform(patch("/api/periods/7").contentType("application/json")
                        .content("{\"startDate\":\"2027-01-03\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.durationDays").value(1))
                .andExpect(jsonPath("$.endDate").value("2027-01-03"));
        mvc.perform(patch("/api/periods/7").contentType("application/json")
                        .content("{\"startDate\":\"2028-02-28\",\"endDate\":\"2028-03-01\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.durationDays").value(3));
    }

    @Test
    void rejectsReversedAndMalformedDates() throws Exception {
        editablePeriod();
        for (String body : new String[]{"{\"startDate\":\"2027-01-04\"}",
                "{\"startDate\":\"invalid\"}", "{\"startDate\":null,\"endDate\":null}"}) {
            mvc.perform(patch("/api/periods/7").contentType("application/json").content(body))
                    .andExpect(status().isBadRequest());
        }
        verify(dao, never()).updateDates(anyLong(), anyLong(), any(), anyInt());
        verify(dao, never()).updateDuration(anyLong(), anyLong(), anyInt());
    }

    @Test
    void deletesOnlyOwnedPeriod() throws Exception {
        editablePeriod();
        when(dao.delete(1L, 7L)).thenReturn(true);
        mvc.perform(delete("/api/periods/7")).andExpect(status().isNoContent());
        verify(dao).delete(1L, 7L);
        mvc.perform(delete("/api/periods/99")).andExpect(status().isNotFound());
        verify(dao, never()).delete(1L, 99L);
    }

}
