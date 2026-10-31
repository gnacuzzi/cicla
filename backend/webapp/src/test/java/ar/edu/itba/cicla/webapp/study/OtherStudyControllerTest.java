package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.*;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.*;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.mockito.ArgumentCaptor;
import org.springframework.http.converter.ByteArrayHttpMessageConverter;
import org.springframework.http.converter.json.MappingJackson2HttpMessageConverter;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class OtherStudyControllerTest {
    private static final LocalDate STUDY_DATE = LocalDate.of(2026, 10, 10);
    private static final StudyCategory CATEGORY = StudyCategory.ULTRASOUND;

    private static final UUID KEY = UUID.randomUUID();
    private static final byte[] PDF = {1, 2, 3};
    private OtherStudyService service;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        service = mock(OtherStudyService.class);
        ObjectMapper json = new ObjectMapper()
                .registerModule(new JavaTimeModule())
                .disable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS);
        mvc = MockMvcBuilders.standaloneSetup(new OtherStudyController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .setMessageConverters(new ByteArrayHttpMessageConverter(),
                        new MappingJackson2HttpMessageConverter(json))
                .build();
    }

    @AfterEach
    void clearIdentity() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void deleteUsesSessionPatientAndHidesMissingOrForeignStudies() throws Exception {
        when(service.deleteById(1L, 7L)).thenReturn(true);
        mvc.perform(delete("/api/other-studies/7").param("patientId", "99"))
                .andExpect(status().isNoContent()).andExpect(content().string(""));
        mvc.perform(delete("/api/other-studies/8"))
                .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("STUDY_NOT_FOUND"));
        verify(service).deleteById(1L, 7L);
        verify(service).deleteById(1L, 8L);
        verify(service, never()).deleteById(eq(99L), anyLong());
    }

    @Test
    void uploadsForAuthenticatedPatientAndStripsClientPath() throws Exception {
        var now = Instant.now();
        when(service.upload(eq(1L), eq(KEY), any(), any(), any())).thenReturn(new OtherStudy(7L, 1L, "ecografia.pdf",
                new AnalysisDocumentMetadata(9L, "ecografia.pdf", "application/pdf", PDF.length, "private-hash", now), now, STUDY_DATE, CATEGORY));
        mvc.perform(multipart("/api/other-studies")
                .file(new MockMultipartFile("document", "C:\\Users\\ana\\ecografia.pdf", "application/pdf", PDF))
                .param("patientId", "99").param("studyDate", "2026-10-10").param("category", "ULTRASOUND").header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isCreated())
                .andExpect(header().string("Location", "/api/other-studies/7"))
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.name").value("ecografia.pdf"))
                .andExpect(jsonPath("$.studyDate").value("2026-10-10"))
                .andExpect(jsonPath("$.category").value("ULTRASOUND"))
                .andExpect(jsonPath("$.document.fileName").value("ecografia.pdf"))
                .andExpect(jsonPath("$.document.sizeBytes").value(3))
                .andExpect(jsonPath("$.createdAt").exists())
                .andExpect(jsonPath("$.patientId").doesNotExist())
                .andExpect(jsonPath("$.document.sha256").doesNotExist())
                .andExpect(jsonPath("$.results").doesNotExist());
        var captor = ArgumentCaptor.forClass(NewAnalysisDocument.class);
        verify(service).upload(eq(1L), eq(KEY), captor.capture(), eq(STUDY_DATE), eq(CATEGORY));
        assertEquals("ecografia.pdf", captor.getValue().fileName());
        assertArrayEquals(PDF, captor.getValue().content());
    }

    @Test
    void rejectsMissingOrMalformedKeyAndMissingDocument() throws Exception {
        mvc.perform(multipart("/api/other-studies").file(file())).andExpect(status().isBadRequest());
        mvc.perform(multipart("/api/other-studies").file(file()).header("Idempotency-Key", "invalid"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        mvc.perform(multipart("/api/other-studies").param("studyDate", "2026-10-10").param("category", "ULTRASOUND").header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isBadRequest());
        verifyNoInteractions(service);
    }

    @ParameterizedTest
    @CsvSource({"UNSUPPORTED_DOCUMENT_TYPE,415", "DOCUMENT_TOO_LARGE,413", "INVALID_PDF,422", "PASSWORD_PROTECTED_PDF,422"})
    void mapsDocumentRejectionsToHttpStatus(DocumentRejectionReason reason, int statusCode) throws Exception {
        when(service.upload(anyLong(), any(), any(), any(), any())).thenThrow(new InvalidAnalysisDocumentException(reason, "Documento inválido"));
        mvc.perform(multipart("/api/other-studies").file(file()).param("studyDate", "2026-10-10").param("category", "ULTRASOUND").header("Idempotency-Key", KEY.toString()))
                .andExpect(status().is(statusCode)).andExpect(jsonPath("$.code").value(reason.name()));
    }

    @Test
    void rejectsReusedKeyWithConflict() throws Exception {
        when(service.upload(anyLong(), any(), any(), any(), any())).thenThrow(new IdempotencyKeyReusedException());
        mvc.perform(multipart("/api/other-studies").file(file()).param("studyDate", "2026-10-10").param("category", "ULTRASOUND").header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("IDEMPOTENCY_KEY_REUSED"));
    }

    @Test
    void listsOnlySessionPatientsStudies() throws Exception {
        var now = Instant.now();
        var study = new OtherStudy(7L, 1L, "ecografia.pdf",
                new AnalysisDocumentMetadata(9L, "ecografia.pdf", "application/pdf", PDF.length, "hash", now), now, STUDY_DATE, CATEGORY);
        when(service.findByPatientId(1L)).thenReturn(List.of(study));
        mvc.perform(get("/api/other-studies").param("patientId", "99"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(7))
                .andExpect(jsonPath("$[0].name").value("ecografia.pdf"));
        verify(service).findByPatientId(1L);
    }

    @Test
    void createdLocationRetrievesTheOwnedStudyAndHidesMissingOrForeignOnes() throws Exception {
        var now = Instant.now();
        var study = new OtherStudy(7L, 1L, "ecografia.pdf",
                new AnalysisDocumentMetadata(9L, "ecografia.pdf", "application/pdf", PDF.length, "hash", now),
                now, STUDY_DATE, CATEGORY);
        when(service.upload(eq(1L), eq(KEY), any(), eq(STUDY_DATE), eq(CATEGORY))).thenReturn(study);
        when(service.findById(1L, 7L)).thenReturn(Optional.of(study));

        String location = mvc.perform(multipart("/api/other-studies").file(file())
                        .param("studyDate", STUDY_DATE.toString()).param("category", CATEGORY.name())
                        .header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getHeader("Location");

        assertNotNull(location);
        mvc.perform(get(location).param("patientId", "99"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.name").value("ecografia.pdf"))
                .andExpect(jsonPath("$.studyDate").value("2026-10-10"))
                .andExpect(jsonPath("$.category").value("ULTRASOUND"))
                .andExpect(jsonPath("$.document.fileName").value("ecografia.pdf"))
                .andExpect(jsonPath("$.patientId").doesNotExist())
                .andExpect(jsonPath("$.document.sha256").doesNotExist());
        mvc.perform(get("/api/other-studies/8"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("STUDY_NOT_FOUND"));

        verify(service).findById(1L, 7L);
        verify(service).findById(1L, 8L);
        verify(service, never()).findById(eq(99L), anyLong());
    }

    @Test
    void returnsOriginalPdfAndHidesMissingOrForeignDocument() throws Exception {
        var metadata = new AnalysisDocumentMetadata(9L, "ecografia.pdf", "application/pdf", PDF.length, "hash", Instant.now());
        when(service.findDocumentByStudyId(1L, 7L)).thenReturn(Optional.of(new AnalysisDocument(metadata, PDF)));
        mvc.perform(get("/api/other-studies/7/document"))
                .andExpect(status().isOk()).andExpect(content().contentType("application/pdf"))
                .andExpect(content().bytes(PDF));
        mvc.perform(get("/api/other-studies/8/document"))
                .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("STUDY_NOT_FOUND"));
        verify(service).findDocumentByStudyId(1L, 7L);
    }

    @ParameterizedTest
    @CsvSource({",ULTRASOUND", "2026-10-10,", "not-a-date,ULTRASOUND", "2026-10-10,UNKNOWN"})
    void requiresValidDateAndPredefinedCategory(String date, String category) throws Exception {
        var request = multipart("/api/other-studies").file(file()).header("Idempotency-Key", KEY.toString());
        if (date != null) request.param("studyDate", date);
        if (category != null) request.param("category", category);
        mvc.perform(request).andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        verifyNoInteractions(service);
    }

    @Test
    void editsMetadataForSessionPatientAndReturnsUpdatedStudy() throws Exception {
        var now = Instant.now();
        var updated = new OtherStudy(7L, 1L, "Control", new AnalysisDocumentMetadata(9L, "original.pdf", "application/pdf", 3, "hash", now),
                now, STUDY_DATE, CATEGORY);
        when(service.update(1L, 7L, "Control", STUDY_DATE, CATEGORY)).thenReturn(Optional.of(updated));
        mvc.perform(patch("/api/other-studies/7").param("patientId", "99").contentType("application/json")
                .content("{\"name\":\"Control\",\"studyDate\":\"2026-10-10\",\"category\":\"ULTRASOUND\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.name").value("Control"))
                .andExpect(jsonPath("$.document.fileName").value("original.pdf"));
        verify(service).update(1L, 7L, "Control", STUDY_DATE, CATEGORY);
    }

    @Test
    void editingUnknownOrForeignStudyReturnsNotFound() throws Exception {
        mvc.perform(patch("/api/other-studies/7").contentType("application/json")
                .content("{\"name\":\"Control\",\"studyDate\":\"2026-10-10\",\"category\":\"ULTRASOUND\"}"))
                .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("STUDY_NOT_FOUND"));
    }

    @ParameterizedTest
    @org.junit.jupiter.params.provider.ValueSource(strings = {"{", "null", "{\"category\":\"UNKNOWN\"}", "{\"studyDate\":\"not-a-date\"}"})
    void rejectsMalformedEditRequest(String body) throws Exception {
        mvc.perform(patch("/api/other-studies/7").contentType("application/json").content(body))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        verifyNoInteractions(service);
    }

    @Test
    void duplicateNameReturnsAFieldErrorWithoutSaving() throws Exception {
        when(service.update(1L, 7L, "Mamo", STUDY_DATE, CATEGORY)).thenThrow(new DuplicateStudyNameException());
        mvc.perform(patch("/api/other-studies/7").contentType("application/json")
                .content("{\"name\":\"Mamo\",\"studyDate\":\"2026-10-10\",\"category\":\"ULTRASOUND\"}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("STUDY_NAME_ALREADY_EXISTS"))
                .andExpect(jsonPath("$.fieldErrors.name").value("Ya tenés un estudio con ese nombre. Elegí otro nombre."));
    }

    private MockMultipartFile file() {
        return new MockMultipartFile("document", "ecografia.pdf", "application/pdf", PDF);
    }
}
