package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.BloodAnalysisValidationException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.analysis.exception.StaleAnalysisVersionException;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.mockito.ArgumentCaptor;
import org.springframework.http.converter.ByteArrayHttpMessageConverter;
import org.springframework.http.converter.json.MappingJackson2HttpMessageConverter;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.multipart.MaxUploadSizeExceededException;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class BloodAnalysisControllerTest {
    private static final byte[] PDF = "%PDF-1.7 contenido".getBytes(StandardCharsets.UTF_8);
    private static final UUID KEY = UUID.fromString("5b0f1c3e-8a52-4d7e-9a8c-2f2e6f1d9a10");

    private BloodAnalysisService service;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        service = mock(BloodAnalysisService.class);
        ObjectMapper json = new ObjectMapper()
                .registerModule(new JavaTimeModule())
                .disable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS);
        mvc = MockMvcBuilders.standaloneSetup(new BloodAnalysisController(service))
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
    void createsPendingAnalysisForAuthenticatedPatient() throws Exception {
        when(service.upload(eq(1L), eq(KEY), any())).thenReturn(pendingAnalysis());

        mvc.perform(upload(pdf("C:\\Users\\ana\\laboratorio.pdf")).header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isCreated())
                .andExpect(header().string("Location", "/api/analyses/37"))
                .andExpect(jsonPath("$.id").value(37))
                .andExpect(jsonPath("$.status").value("PENDING_REVIEW"))
                .andExpect(jsonPath("$.extractionStatus").value("FAILED"))
                .andExpect(jsonPath("$.analysisDate").doesNotExist())
                .andExpect(jsonPath("$.document.id").value(81))
                .andExpect(jsonPath("$.document.fileName").value("laboratorio.pdf"))
                .andExpect(jsonPath("$.document.sizeBytes").value(PDF.length))
                .andExpect(jsonPath("$.document.sha256").doesNotExist())
                .andExpect(jsonPath("$.results").isEmpty())
                .andExpect(jsonPath("$.extractionIssues").isEmpty());

        ArgumentCaptor<NewAnalysisDocument> document = ArgumentCaptor.forClass(NewAnalysisDocument.class);
        verify(service).upload(eq(1L), eq(KEY), document.capture());
        assertEquals("laboratorio.pdf", document.getValue().fileName());
        assertEquals("application/pdf", document.getValue().contentType());
        assertArrayEquals(PDF, document.getValue().content());
    }

    @Test
    void listsAuthenticatedPatientsConfirmedAnalysesInServiceOrder() throws Exception {
        BloodAnalysis newest = confirmedAnalysis(39L, LocalDate.of(2026, 10, 10), "octubre.pdf");
        BloodAnalysis oldest = confirmedAnalysis(38L, LocalDate.of(2026, 9, 1), "septiembre.pdf");
        when(service.listConfirmed(1L)).thenReturn(List.of(newest, oldest));

        mvc.perform(get("/api/analyses"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].id").value(39))
                .andExpect(jsonPath("$[0].status").value("CONFIRMED"))
                .andExpect(jsonPath("$[0].analysisDate").value("2026-10-10"))
                .andExpect(jsonPath("$[0].document.fileName").value("octubre.pdf"))
                .andExpect(jsonPath("$[1].id").value(38))
                .andExpect(jsonPath("$[1].analysisDate").value("2026-09-01"));

        verify(service).listConfirmed(1L);
    }

    @Test
    void returnsEmptyListWhenPatientHasNoConfirmedAnalyses() throws Exception {
        when(service.listConfirmed(1L)).thenReturn(List.of());

        mvc.perform(get("/api/analyses"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$").isEmpty());

        verify(service).listConfirmed(1L);
    }

    @Test
    void listsAuthenticatedPatientsPendingAnalysesWhenRequested() throws Exception {
        BloodAnalysis pending = correctedPendingAnalysis();
        when(service.listPending(1L)).thenReturn(List.of(pending));

        mvc.perform(get("/api/analyses").queryParam("status", "PENDING_REVIEW"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].id").value(37))
                .andExpect(jsonPath("$[0].status").value("PENDING_REVIEW"));

        verify(service).listPending(1L);
        verify(service, never()).listConfirmed(anyLong());
    }

    @Test
    void rejectsUnsupportedAnalysisStatusFilter() throws Exception {
        mvc.perform(get("/api/analyses").queryParam("status", "DELETED"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));

        verifyNoInteractions(service);
    }

    @Test
    void opensAuthenticatedPatientsAnalysisWithResultsAndDocumentMetadata() throws Exception {
        BloodAnalysis analysis = confirmedReviewedAnalysis();
        when(service.findById(1L, 37L)).thenReturn(Optional.of(analysis));

        mvc.perform(get("/api/analyses/37"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(37))
                .andExpect(jsonPath("$.status").value("CONFIRMED"))
                .andExpect(jsonPath("$.analysisDate").value("2026-10-11"))
                .andExpect(jsonPath("$.document.id").value(81))
                .andExpect(jsonPath("$.document.fileName").value("laboratorio.pdf"))
                .andExpect(jsonPath("$.results.length()").value(2))
                .andExpect(jsonPath("$.results[0].originalName").value("Glucosa en sangre"))
                .andExpect(jsonPath("$.results[0].value").value("92"));

        verify(service).findById(1L, 37L);
    }

    @Test
    void returnsOriginalResultDataWithoutNormalizingIt() throws Exception {
        BloodAnalysis base = confirmedReviewedAnalysis();
        ReferenceRange originalRange = new ReferenceRange("70,0", "100,0", "70,0 - 100,0 mg/dl");
        AnalysisResult original = new AnalysisResult(501L, base.id(), 0, "  Glucemia (1):  ", "92,5",
                AnalysisValueType.NUMERIC, "mg/dl", originalRange, ResultClassification.WITHIN_RANGE,
                ClassificationReason.VALUE_WITHIN_RANGE,
                BiomarkerAssociation.matched(AssociationReason.NORMALIZED_ALIAS_AND_UNIT,
                        "GLUCOSE_SERUM_PLASMA"));
        BloodAnalysis analysis = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                base.extractionStatus(), base.analysisDate(), List.of(original), List.of(), base.createdAt(),
                base.updatedAt(), base.confirmedAt());
        when(service.findById(1L, 37L)).thenReturn(Optional.of(analysis));

        mvc.perform(get("/api/analyses/37"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].originalName").value("  Glucemia (1):  "))
                .andExpect(jsonPath("$.results[0].value").value("92,5"))
                .andExpect(jsonPath("$.results[0].unit").value("mg/dl"))
                .andExpect(jsonPath("$.results[0].referenceRange.minimum").value("70,0"))
                .andExpect(jsonPath("$.results[0].referenceRange.maximum").value("100,0"))
                .andExpect(jsonPath("$.results[0].referenceRange.originalText")
                        .value("70,0 - 100,0 mg/dl"))
                .andExpect(jsonPath("$.results[0].referenceRange.minimumInclusive").value(true))
                .andExpect(jsonPath("$.results[0].referenceRange.maximumInclusive").value(true));

        verify(service).findById(1L, 37L);
    }

    @Test
    void exposesMatchedAmbiguousAndUnmatchedBiomarkerAssociations() throws Exception {
        BloodAnalysis base = confirmedReviewedAnalysis();
        List<AnalysisResult> results = List.of(
                resultWithAssociation(501L, base.id(), 0, "Glucemia", "92", "mg/dL",
                        BiomarkerAssociation.matched(AssociationReason.EXACT_ALIAS_AND_UNIT,
                                "GLUCOSE_SERUM_PLASMA")),
                resultWithAssociation(502L, base.id(), 1, "T4", "1.2", "ng/dL",
                        BiomarkerAssociation.ambiguous(AssociationReason.INSUFFICIENT_SPECIFICITY,
                                List.of("FREE_T4_SERUM_PLASMA"))),
                resultWithAssociation(503L, base.id(), 2, "Marcador desconocido", "5", "mg/dL",
                        BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH)));
        BloodAnalysis analysis = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                base.extractionStatus(), base.analysisDate(), results, base.extractionIssues(), base.createdAt(),
                base.updatedAt(), base.confirmedAt());
        when(service.findById(1L, 37L)).thenReturn(Optional.of(analysis));

        mvc.perform(get("/api/analyses/37"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].association.status").value("MATCHED"))
                .andExpect(jsonPath("$.results[0].association.reason").value("EXACT_ALIAS_AND_UNIT"))
                .andExpect(jsonPath("$.results[0].association.biomarkerCode")
                        .value("GLUCOSE_SERUM_PLASMA"))
                .andExpect(jsonPath("$.results[0].association.candidateCodes").isEmpty())
                .andExpect(jsonPath("$.results[1].association.status").value("AMBIGUOUS"))
                .andExpect(jsonPath("$.results[1].association.reason").value("INSUFFICIENT_SPECIFICITY"))
                .andExpect(jsonPath("$.results[1].association.biomarkerCode")
                        .value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.results[1].association.candidateCodes[0]")
                        .value("FREE_T4_SERUM_PLASMA"))
                .andExpect(jsonPath("$.results[2].association.status").value("UNMATCHED"))
                .andExpect(jsonPath("$.results[2].association.reason").value("NO_CATALOG_MATCH"))
                .andExpect(jsonPath("$.results[2].association.biomarkerCode")
                        .value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.results[2].association.candidateCodes").isEmpty());
    }

    @Test
    void explainsWhenAResultHasAnAmbiguousReferenceRange() throws Exception {
        BloodAnalysis base = confirmedReviewedAnalysis();
        AnalysisResult ambiguous = new AnalysisResult(501L, base.id(), 0, "Estradiol", "78",
                AnalysisValueType.NUMERIC, "pg/mL",
                new ReferenceRange(null, null, "Fase folicular: 20-140; fase lutea: 35-250 pg/mL"),
                ResultClassification.UNCLASSIFIED, ClassificationReason.AMBIGUOUS_REFERENCE_RANGE,
                BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH));
        BloodAnalysis analysis = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                base.extractionStatus(), base.analysisDate(), List.of(ambiguous), List.of(), base.createdAt(),
                base.updatedAt(), base.confirmedAt());
        when(service.findById(1L, 37L)).thenReturn(Optional.of(analysis));

        mvc.perform(get("/api/analyses/37"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.results[0].classification").value("UNCLASSIFIED"))
                .andExpect(jsonPath("$.results[0].classificationReason")
                        .value("AMBIGUOUS_REFERENCE_RANGE"));
    }

    // Las advertencias se guardan por posición del resultado y la respuesta las expone con su identificador.
    @Test
    void reportsExtractionIssuesWithTheResultTheyPointTo() throws Exception {
        BloodAnalysis corrected = correctedPendingAnalysis();
        BloodAnalysis analysis = new BloodAnalysis(corrected.id(), corrected.patientId(), corrected.document(),
                corrected.status(), ExtractionStatus.PARTIAL, corrected.analysisDate(), corrected.results(),
                List.of(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_REVIEW_REQUIRED),
                        ExtractionIssue.forResult(1, ExtractionIssueCode.UNIT_NOT_EXTRACTED)),
                corrected.createdAt(), corrected.updatedAt(), corrected.confirmedAt());
        when(service.findById(1L, 37L)).thenReturn(Optional.of(analysis));

        mvc.perform(get("/api/analyses/37"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.extractionIssues.length()").value(2))
                .andExpect(jsonPath("$.extractionIssues[0].resultId").doesNotExist())
                .andExpect(jsonPath("$.extractionIssues[0].field").value("analysisDate"))
                .andExpect(jsonPath("$.extractionIssues[0].code").value("DATE_REVIEW_REQUIRED"))
                .andExpect(jsonPath("$.extractionIssues[0].message")
                        .value("Revisá que la fecha extraída coincida con el documento."))
                .andExpect(jsonPath("$.extractionIssues[1].resultId").value(502))
                .andExpect(jsonPath("$.extractionIssues[1].field").value("unit"))
                .andExpect(jsonPath("$.extractionIssues[1].code").value("UNIT_NOT_EXTRACTED"))
                .andExpect(jsonPath("$.extractionIssues[1].message")
                        .value("No se pudo identificar la unidad. Revisala en el documento."));
    }

    @Test
    void hidesMissingOrOtherPatientsAnalysisDuringOpening() throws Exception {
        when(service.findById(1L, 99L)).thenReturn(Optional.empty());

        mvc.perform(get("/api/analyses/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("ANALYSIS_NOT_FOUND"));

        verify(service).findById(1L, 99L);
    }

    @Test
    void downloadsAuthenticatedPatientsOriginalDocument() throws Exception {
        AnalysisDocument document = new AnalysisDocument(confirmedReviewedAnalysis().document(), PDF);
        when(service.findDocumentByAnalysisId(1L, 37L)).thenReturn(Optional.of(document));

        mvc.perform(get("/api/analyses/37/document"))
                .andExpect(status().isOk())
                .andExpect(content().contentType("application/pdf"))
                .andExpect(header().longValue("Content-Length", PDF.length))
                .andExpect(header().string("Content-Disposition",
                        org.hamcrest.Matchers.allOf(
                                org.hamcrest.Matchers.startsWith("attachment;"),
                                org.hamcrest.Matchers.containsString("laboratorio.pdf"))))
                .andExpect(content().bytes(PDF));

        verify(service).findDocumentByAnalysisId(1L, 37L);
    }

    @Test
    void hidesMissingOrOtherPatientsOriginalDocument() throws Exception {
        when(service.findDocumentByAnalysisId(1L, 99L)).thenReturn(Optional.empty());

        mvc.perform(get("/api/analyses/99/document"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("ANALYSIS_NOT_FOUND"));

        verify(service).findDocumentByAnalysisId(1L, 99L);
    }

    @Test
    void deletesAuthenticatedPatientsAnalysis() throws Exception {
        when(service.deleteById(1L, 37L)).thenReturn(true);

        mvc.perform(delete("/api/analyses/37"))
                .andExpect(status().isNoContent())
                .andExpect(content().string(""));

        verify(service).deleteById(1L, 37L);
    }

    @Test
    void hidesMissingOrOtherPatientsAnalysisDuringDeletion() throws Exception {
        when(service.deleteById(1L, 99L)).thenReturn(false);

        mvc.perform(delete("/api/analyses/99"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("ANALYSIS_NOT_FOUND"));

        verify(service).deleteById(1L, 99L);
    }

    @Test
    void updatesPendingAnalysisWithAuthenticatedPatientsCorrections() throws Exception {
        BloodAnalysis updated = correctedPendingAnalysis();
        when(service.update(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 11)), any()))
                .thenReturn(Optional.of(updated));

        mvc.perform(patch("/api/analyses/37")
                        .contentType("application/json")
                        .content("""
                                {
                                  "version": 0,
                                  "analysisDate": "2026-10-11",
                                  "results": [
                                    {
                                      "id": 501,
                                      "originalName": "Glucosa en sangre",
                                      "value": "92",
                                      "valueType": "NUMERIC",
                                      "unit": "mg/dL",
                                      "referenceRange": {
                                        "minimum": "70",
                                        "maximum": "100",
                                        "originalText": "70 - 100 mg/dL"
                                      }
                                    },
                                    {
                                      "id": null,
                                      "originalName": "Anticuerpos",
                                      "value": "Negativo",
                                      "unit": null,
                                      "referenceRange": null
                                    }
                                  ]
                                }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(37))
                .andExpect(jsonPath("$.version").value(0))
                .andExpect(jsonPath("$.analysisDate").value("2026-10-11"))
                .andExpect(jsonPath("$.results.length()").value(2))
                .andExpect(jsonPath("$.results[0].originalName").value("Glucosa en sangre"))
                .andExpect(jsonPath("$.results[0].classification").value("WITHIN_RANGE"))
                .andExpect(jsonPath("$.results[0].classificationReason").value("VALUE_WITHIN_RANGE"));

        @SuppressWarnings("unchecked")
        ArgumentCaptor<List<PendingAnalysisResultUpdate>> results = ArgumentCaptor.forClass(List.class);
        verify(service).update(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 11)), results.capture());
        verify(service, never()).findById(anyLong(), anyLong());
        assertEquals(501L, results.getValue().getFirst().id());
        assertEquals(0, results.getValue().getFirst().position());
        assertEquals(AnalysisValueType.NUMERIC, results.getValue().getFirst().valueType());
        assertEquals(ResultClassification.UNCLASSIFIED, results.getValue().getFirst().classification());
        assertEquals(1, results.getValue().get(1).position());
        assertEquals(null, results.getValue().get(1).valueType());
        assertEquals(ResultClassification.UNCLASSIFIED, results.getValue().get(1).classification());
    }

    @Test
    void updatesConfirmedAnalysisWithAuthenticatedPatientsCorrections() throws Exception {
        BloodAnalysis confirmed = confirmedReviewedAnalysis();
        when(service.update(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 11)), any()))
                .thenReturn(Optional.of(confirmed));

        mvc.perform(patch("/api/analyses/37")
                        .contentType("application/json")
                        .content(reviewedAnalysisJson()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(37))
                .andExpect(jsonPath("$.status").value("CONFIRMED"))
                .andExpect(jsonPath("$.analysisDate").value("2026-10-11"))
                .andExpect(jsonPath("$.results[0].id").value(501))
                .andExpect(jsonPath("$.results[0].originalName").value("Glucosa en sangre"))
                .andExpect(jsonPath("$.results[0].classification").value("WITHIN_RANGE"))
                .andExpect(jsonPath("$.results[0].classificationReason").value("VALUE_WITHIN_RANGE"));

        @SuppressWarnings("unchecked")
        ArgumentCaptor<List<PendingAnalysisResultUpdate>> results = ArgumentCaptor.forClass(List.class);
        verify(service).update(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 11)), results.capture());
        assertEquals(501L, results.getValue().getFirst().id());
        assertEquals(0, results.getValue().getFirst().position());
        assertEquals(AnalysisValueType.NUMERIC, results.getValue().getFirst().valueType());
        assertEquals(null, results.getValue().get(1).id());
    }

    @Test
    void hidesMissingOrOtherPatientsAnalysisAsNotFound() throws Exception {
        when(service.update(eq(1L), eq(99L), eq(0L), any(), any())).thenReturn(Optional.empty());

        mvc.perform(patch("/api/analyses/99")
                        .contentType("application/json")
                        .content("{\"version\":0,\"analysisDate\":null,\"results\":[]}"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("ANALYSIS_NOT_FOUND"));

        verify(service).update(eq(1L), eq(99L), eq(0L), any(), any());
        verify(service, never()).findById(anyLong(), anyLong());
    }

    @Test
    void returnsConflictWhenTheServiceDetectsAChangedState() throws Exception {
        when(service.update(eq(1L), eq(37L), eq(0L), any(), any()))
                .thenThrow(new IllegalStateException("Only pending analyses can be updated"));

        mvc.perform(patch("/api/analyses/37")
                        .contentType("application/json")
                        .content("{\"version\":0,\"analysisDate\":null,\"results\":[]}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_ANALYSIS_STATE"));
    }

    @Test
    void returnsConflictWhenTheAnalysisVersionIsStale() throws Exception {
        when(service.update(eq(1L), eq(37L), eq(0L), any(), any()))
                .thenThrow(new StaleAnalysisVersionException());

        mvc.perform(patch("/api/analyses/37")
                        .contentType("application/json")
                        .content("{\"version\":0,\"analysisDate\":null,\"results\":[]}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("STALE_ANALYSIS_VERSION"))
                .andExpect(jsonPath("$.message").value(
                        "El análisis cambió desde que lo abriste. Volvé a cargarlo antes de guardar."));
    }

    @Test
    void returnsClinicalValidationErrorsByResultField() throws Exception {
        when(service.update(eq(1L), eq(37L), eq(0L), any(), any()))
                .thenThrow(new BloodAnalysisValidationException("Revisá los resultados del análisis.",
                        java.util.Map.of("results[0].value", "Este resultado requiere un valor numérico.")));

        mvc.perform(patch("/api/analyses/37")
                        .contentType("application/json")
                        .content(reviewedAnalysisJson()))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.message").value("Revisá los resultados del análisis."))
                .andExpect(jsonPath("$.fieldErrors['results[0].value']")
                        .value("Este resultado requiere un valor numérico."));
    }

    @Test
    void rejectsDraftWithoutResults() throws Exception {
        mvc.perform(patch("/api/analyses/37")
                        .contentType("application/json")
                        .content("{\"analysisDate\":\"2026-10-11\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.fieldErrors.results").value("Los resultados son obligatorios."));

        verifyNoInteractions(service);
    }

    @Test
    void confirmsReviewedAnalysisForAuthenticatedPatient() throws Exception {
        BloodAnalysis confirmed = confirmedReviewedAnalysis();
        when(service.confirm(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 11)), any()))
                .thenReturn(Optional.of(confirmed));

        mvc.perform(put("/api/analyses/37/confirmation")
                        .contentType("application/json")
                        .content(reviewedAnalysisJson()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(37))
                .andExpect(jsonPath("$.status").value("CONFIRMED"))
                .andExpect(jsonPath("$.analysisDate").value("2026-10-11"))
                .andExpect(jsonPath("$.results.length()").value(2))
                .andExpect(jsonPath("$.results[0].value").value("92"));

        @SuppressWarnings("unchecked")
        ArgumentCaptor<List<NewAnalysisResult>> results = ArgumentCaptor.forClass(List.class);
        verify(service).confirm(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 11)), results.capture());
        assertEquals(List.of(0, 1), results.getValue().stream().map(NewAnalysisResult::position).toList());
        assertEquals(ResultClassification.UNCLASSIFIED, results.getValue().getFirst().classification());
    }

    @Test
    void rejectsFutureConfirmationDateAsValidationFailure() throws Exception {
        when(service.confirm(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 30)), any()))
                .thenThrow(new BloodAnalysisValidationException("Revisá los datos del análisis.",
                        java.util.Map.of("analysisDate", "La fecha del análisis no puede ser posterior a hoy.")));

        mvc.perform(put("/api/analyses/37/confirmation")
                        .contentType("application/json")
                        .content(reviewedAnalysisJson().replace("2026-10-11", "2026-10-30")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.fieldErrors.analysisDate")
                        .value("La fecha del análisis no puede ser posterior a hoy."));

        verify(service).confirm(eq(1L), eq(37L), eq(0L), eq(LocalDate.of(2026, 10, 30)), any());
    }

    @Test
    void hidesMissingOrOtherPatientsAnalysisDuringConfirmation() throws Exception {
        when(service.confirm(eq(1L), eq(99L), eq(0L), any(), any())).thenReturn(Optional.empty());

        mvc.perform(put("/api/analyses/99/confirmation")
                        .contentType("application/json")
                        .content(reviewedAnalysisJson()))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("ANALYSIS_NOT_FOUND"));
    }

    @Test
    void rejectsConfirmationWithDifferentDataAfterAnalysisWasConfirmed() throws Exception {
        when(service.confirm(eq(1L), eq(37L), eq(0L), any(), any()))
                .thenThrow(new IllegalStateException("Analysis was already confirmed with different data"));

        mvc.perform(put("/api/analyses/37/confirmation")
                        .contentType("application/json")
                        .content(reviewedAnalysisJson()))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_ANALYSIS_STATE"));
    }

    @Test
    void rejectsIncompleteConfirmationAsValidationFailure() throws Exception {
        mvc.perform(put("/api/analyses/37/confirmation")
                        .contentType("application/json")
                        .content("{\"analysisDate\":\"2026-10-11\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.fieldErrors.results").value("Los resultados son obligatorios."));

        verifyNoInteractions(service);
    }

    @Test
    void rejectsMissingOrMalformedIdempotencyKeyWithoutCallingService() throws Exception {
        mvc.perform(upload(pdf("laboratorio.pdf")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        mvc.perform(upload(pdf("laboratorio.pdf")).header("Idempotency-Key", "no-es-un-uuid"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));

        verifyNoInteractions(service);
    }

    @Test
    void rejectsRequestWithoutDocumentPart() throws Exception {
        mvc.perform(multipart("/api/analyses")
                        .file(new MockMultipartFile("otro", "laboratorio.pdf", "application/pdf", PDF))
                        .header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));

        verifyNoInteractions(service);
    }

    @ParameterizedTest
    @CsvSource({
            "UNSUPPORTED_DOCUMENT_TYPE, 415",
            "DOCUMENT_TOO_LARGE, 413",
            "INVALID_PDF, 422",
            "PASSWORD_PROTECTED_PDF, 422"})
    void mapsDocumentRejectionsToContractErrors(DocumentRejectionReason reason, int httpStatus) throws Exception {
        when(service.upload(anyLong(), any(), any()))
                .thenThrow(new InvalidAnalysisDocumentException(reason, "Mensaje para la paciente."));

        mvc.perform(upload(pdf("laboratorio.pdf")).header("Idempotency-Key", KEY.toString()))
                .andExpect(status().is(httpStatus))
                .andExpect(jsonPath("$.code").value(reason.name()))
                .andExpect(jsonPath("$.message").value("Mensaje para la paciente."))
                .andExpect(jsonPath("$.fieldErrors").isEmpty());
    }

    @Test
    void uploadAboveServletLimitIsReportedAsDocumentTooLarge() throws Exception {
        when(service.upload(anyLong(), any(), any())).thenThrow(new MaxUploadSizeExceededException(10L * 1024 * 1024));

        mvc.perform(upload(pdf("laboratorio.pdf")).header("Idempotency-Key", KEY.toString()))
                .andExpect(status().is(413))
                .andExpect(jsonPath("$.code").value("DOCUMENT_TOO_LARGE"));
    }

    @Test
    void reusedIdempotencyKeyIsAConflict() throws Exception {
        when(service.upload(anyLong(), any(), any())).thenThrow(new IdempotencyKeyReusedException());

        mvc.perform(upload(pdf("laboratorio.pdf")).header("Idempotency-Key", KEY.toString()))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("IDEMPOTENCY_KEY_REUSED"));
    }

    private static MockMultipartFile pdf(String fileName) {
        return new MockMultipartFile("document", fileName, "application/pdf", PDF);
    }

    private static MockMultipartHttpServletRequestBuilder upload(MockMultipartFile file) {
        return multipart("/api/analyses").file(file);
    }

    private static String reviewedAnalysisJson() {
        return """
                {
                  "version": 0,
                  "analysisDate": "2026-10-11",
                  "results": [
                    {
                      "id": 501,
                      "originalName": "Glucosa en sangre",
                      "value": "92",
                      "valueType": "NUMERIC",
                      "unit": "mg/dL",
                      "referenceRange": {
                        "minimum": "70",
                        "maximum": "100",
                        "originalText": "70 - 100 mg/dL"
                      }
                    },
                    {
                      "id": null,
                      "originalName": "Anticuerpos",
                      "value": "Negativo",
                      "valueType": "QUALITATIVE",
                      "unit": null,
                      "referenceRange": null
                    }
                  ]
                }
                """;
    }

    private static BloodAnalysis pendingAnalysis() {
        Instant now = Instant.parse("2026-10-12T12:00:00Z");
        var document = new AnalysisDocumentMetadata(81L, "laboratorio.pdf", "application/pdf", PDF.length,
                "0".repeat(64), now);
        return new BloodAnalysis(37L, 1L, document, AnalysisStatus.PENDING_REVIEW, ExtractionStatus.FAILED,
                null, List.of(), List.of(), now, now, null);
    }

    private static BloodAnalysis confirmedAnalysis(long id, LocalDate date, String fileName) {
        Instant now = Instant.parse("2026-10-12T12:00:00Z");
        var document = new AnalysisDocumentMetadata(id + 100, fileName, "application/pdf", PDF.length,
                "0".repeat(64), now);
        return new BloodAnalysis(id, 1L, document, AnalysisStatus.CONFIRMED, ExtractionStatus.COMPLETED,
                date, List.of(), List.of(), now, now, now);
    }

    private static BloodAnalysis correctedPendingAnalysis() {
        BloodAnalysis pending = pendingAnalysis();
        List<AnalysisResult> results = List.of(
                new AnalysisResult(501L, pending.id(), 0, "Glucosa en sangre", "92",
                        AnalysisValueType.NUMERIC, "mg/dL", new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                        ResultClassification.WITHIN_RANGE),
                new AnalysisResult(502L, pending.id(), 1, "Anticuerpos", "Negativo",
                        AnalysisValueType.UNKNOWN, null, null, ResultClassification.UNCLASSIFIED));
        return new BloodAnalysis(pending.id(), pending.patientId(), pending.document(), pending.status(),
                pending.extractionStatus(), LocalDate.of(2026, 10, 11), results, List.of(), pending.createdAt(),
                pending.updatedAt(), pending.confirmedAt());
    }

    private static BloodAnalysis confirmedReviewedAnalysis() {
        BloodAnalysis reviewed = correctedPendingAnalysis();
        return new BloodAnalysis(reviewed.id(), reviewed.patientId(), reviewed.document(), AnalysisStatus.CONFIRMED,
                reviewed.extractionStatus(), reviewed.analysisDate(), reviewed.results(), List.of(),
                reviewed.createdAt(), reviewed.updatedAt(), Instant.parse("2026-10-12T13:00:00Z"));
    }

    private static AnalysisResult resultWithAssociation(long id, long analysisId, int position,
                                                        String originalName, String value, String unit,
                                                        BiomarkerAssociation association) {
        return new AnalysisResult(id, analysisId, position, originalName, value, AnalysisValueType.NUMERIC,
                unit, null, ResultClassification.UNCLASSIFIED, association);
    }
}
