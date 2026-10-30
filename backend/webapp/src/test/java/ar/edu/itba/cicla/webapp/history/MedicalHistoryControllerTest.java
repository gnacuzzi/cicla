package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.interfaces.history.MedicalHistoryService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.model.history.MedicalHistoryCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.model.study.OtherStudy;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.converter.json.MappingJackson2HttpMessageConverter;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class MedicalHistoryControllerTest {
    private MedicalHistoryService service;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        service = mock(MedicalHistoryService.class);
        ObjectMapper json = new ObjectMapper().registerModule(new JavaTimeModule())
                .disable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS);
        mvc = MockMvcBuilders.standaloneSetup(new MedicalHistoryController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .setMessageConverters(new MappingJackson2HttpMessageConverter(json)).build();
    }

    @AfterEach
    void clearIdentity() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void delegatesFiltersAndAuthenticatedPatientAndReturnsTheReadModel() throws Exception {
        var query = new MedicalHistoryQuery(LocalDate.parse("2026-09-01"),
                LocalDate.parse("2026-09-30"), Set.of(MedicalHistoryCategory.BLOOD_ANALYSIS));
        when(service.get(1L, query)).thenReturn(new MedicalHistory(null, List.of(), List.of(), List.of()));

        mvc.perform(get("/api/medical-history")
                        .param("from", "2026-09-01")
                        .param("to", "2026-09-30")
                        .param("categories", "BLOOD_ANALYSIS")
                        .param("patientId", "999"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.currentContraceptive").doesNotExist())
                .andExpect(jsonPath("$.menstruations").isEmpty())
                .andExpect(jsonPath("$.studies").isEmpty())
                .andExpect(jsonPath("$.biomarkers").isEmpty());

        verify(service).get(1L, query);
    }

    @Test
    void rejectsPartialOrReversedDateRanges() throws Exception {
        mvc.perform(get("/api/medical-history").param("from", "2026-09-01"))
                .andExpect(status().isBadRequest());
        mvc.perform(get("/api/medical-history").param("from", "2026-10-01")
                        .param("to", "2026-09-01"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void returnsLegacyStudiesWithUnknownMetadataAndDocumentAccess() throws Exception {
        var createdAt = Instant.parse("2026-09-10T10:00:00Z");
        var document = new AnalysisDocumentMetadata(8L, "estudio.pdf", "application/pdf",
                100, "hash", createdAt);
        var study = new OtherStudy(7L, 1L, "Estudio legado", document, createdAt,
                null, null);
        var history = new MedicalHistory(null, List.of(),
                List.of(MedicalHistory.Study.otherStudy(study)), List.of());
        when(service.get(1L, MedicalHistoryQuery.all())).thenReturn(history);

        mvc.perform(get("/api/medical-history"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.studies[0].date").doesNotExist())
                .andExpect(jsonPath("$.studies[0].otherStudy.id").value(7))
                .andExpect(jsonPath("$.studies[0].otherStudy.studyDate").doesNotExist())
                .andExpect(jsonPath("$.studies[0].otherStudy.category").doesNotExist())
                .andExpect(jsonPath("$.studies[0].otherStudy.document.id").value(8));

        verify(service).get(1L, MedicalHistoryQuery.all());
    }
}
