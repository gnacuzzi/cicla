package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerEvolution;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.MeasurementPlot;
import ar.edu.itba.cicla.model.analysis.PlotExclusionReason;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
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

class BiomarkerControllerTest {
    private BiomarkerService service;
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        var patient = new PatientAccount(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        var identity = new PatientIdentity(patient, Instant.now().plusSeconds(3600));
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
        service = mock(BiomarkerService.class);
        ObjectMapper json = new ObjectMapper()
                .registerModule(new JavaTimeModule())
                .disable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS);
        mvc = MockMvcBuilders.standaloneSetup(new BiomarkerController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .setMessageConverters(new MappingJackson2HttpMessageConverter(json))
                .build();
    }

    @AfterEach
    void clearIdentity() {
        SecurityContextHolder.clearContext();
    }

    @Test
    void returnsAuthenticatedPatientsMeasurementsInChronologicalOrder() throws Exception {
        BiomarkerEvolution evolution = new BiomarkerEvolution(glucose(), List.of(
                eligibleMeasurement(501L, 37L, LocalDate.of(2026, 9, 1), "Glucemia"),
                boundedMeasurement(502L, 38L, LocalDate.of(2026, 10, 1), "Glucosa en sangre")));
        when(service.findEvolution(1L, "GLUCOSE_SERUM_PLASMA")).thenReturn(Optional.of(evolution));

        mvc.perform(get("/api/biomarkers/GLUCOSE_SERUM_PLASMA/evolution"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.biomarker.code").value("GLUCOSE_SERUM_PLASMA"))
                .andExpect(jsonPath("$.biomarker.displayName").value("Glucosa"))
                .andExpect(jsonPath("$.biomarker.terminology.system").value("http://loinc.org"))
                .andExpect(jsonPath("$.biomarker.terminology.code").value("2345-7"))
                .andExpect(jsonPath("$.biomarker.terminology.version").value("2.83"))
                .andExpect(jsonPath("$.order").value("ASC"))
                .andExpect(jsonPath("$.measurements.length()").value(2))
                .andExpect(jsonPath("$.measurements[0].resultId").value(501))
                .andExpect(jsonPath("$.measurements[0].analysisId").value(37))
                .andExpect(jsonPath("$.measurements[0].analysisDate").value("2026-09-01"))
                .andExpect(jsonPath("$.measurements[0].originalName").value("Glucemia"))
                .andExpect(jsonPath("$.measurements[0].value").value("92"))
                .andExpect(jsonPath("$.measurements[0].numericValue").value(92))
                .andExpect(jsonPath("$.measurements[0].valueType").value("NUMERIC"))
                .andExpect(jsonPath("$.measurements[0].unit").value("mg/dl"))
                .andExpect(jsonPath("$.measurements[0].normalizedUnit").value("mg/dL"))
                .andExpect(jsonPath("$.measurements[0].referenceRange.minimum").value("70"))
                .andExpect(jsonPath("$.measurements[0].referenceRange.maximum").value("100"))
                .andExpect(jsonPath("$.measurements[0].referenceRange.originalText")
                        .value("70 - 100 mg/dL"))
                .andExpect(jsonPath("$.measurements[0].classification").value("WITHIN_RANGE"))
                .andExpect(jsonPath("$.measurements[0].classificationReason")
                        .value("VALUE_WITHIN_RANGE"))
                .andExpect(jsonPath("$.measurements[0].document.id").value(137))
                .andExpect(jsonPath("$.measurements[0].document.fileName").value("laboratorio.pdf"))
                .andExpect(jsonPath("$.measurements[0].plot.eligibility").value("ELIGIBLE"))
                .andExpect(jsonPath("$.measurements[0].plot.seriesKey")
                        .value("GLUCOSE_SERUM_PLASMA|mg/dL"))
                .andExpect(jsonPath("$.measurements[0].plot.exclusionReason")
                        .value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.measurements[0].links.analysis").value("/api/analyses/37"))
                .andExpect(jsonPath("$.measurements[0].links.document")
                        .value("/api/analyses/37/document"))
                .andExpect(jsonPath("$.measurements[1].resultId").value(502))
                .andExpect(jsonPath("$.measurements[1].analysisDate").value("2026-10-01"))
                .andExpect(jsonPath("$.measurements[1].numericValue")
                        .value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.measurements[1].classification").value("UNCLASSIFIED"))
                .andExpect(jsonPath("$.measurements[1].classificationReason").value("BOUNDED_VALUE"))
                .andExpect(jsonPath("$.measurements[1].plot.eligibility").value("INELIGIBLE"))
                .andExpect(jsonPath("$.measurements[1].plot.seriesKey")
                        .value(org.hamcrest.Matchers.nullValue()))
                .andExpect(jsonPath("$.measurements[1].plot.exclusionReason").value("BOUNDED_VALUE"))
                .andExpect(jsonPath("$.series.length()").value(1))
                .andExpect(jsonPath("$.series[0].key").value("GLUCOSE_SERUM_PLASMA|mg/dL"))
                .andExpect(jsonPath("$.series[0].unit").value("mg/dL"))
                .andExpect(jsonPath("$.series[0].points.length()").value(1))
                .andExpect(jsonPath("$.series[0].points[0].resultId").value(501))
                .andExpect(jsonPath("$.series[0].points[0].analysisId").value(37))
                .andExpect(jsonPath("$.series[0].points[0].analysisDate").value("2026-09-01"))
                .andExpect(jsonPath("$.series[0].points[0].numericValue").value(92))
                .andExpect(jsonPath("$.series[0].points[0].classification").value("WITHIN_RANGE"))
                .andExpect(jsonPath("$.series[0].points[0].classificationReason")
                        .value("VALUE_WITHIN_RANGE"));

        verify(service).findEvolution(1L, "GLUCOSE_SERUM_PLASMA");
    }

    @Test
    void returnsAnEmptyEvolutionForAKnownBiomarker() throws Exception {
        when(service.findEvolution(1L, "GLUCOSE_SERUM_PLASMA"))
                .thenReturn(Optional.of(new BiomarkerEvolution(glucose(), List.of())));

        mvc.perform(get("/api/biomarkers/GLUCOSE_SERUM_PLASMA/evolution"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.order").value("ASC"))
                .andExpect(jsonPath("$.measurements").isEmpty())
                .andExpect(jsonPath("$.series").isEmpty());
    }

    @Test
    void returnsNotFoundForAnUnknownOrInactiveBiomarker() throws Exception {
        when(service.findEvolution(1L, "UNKNOWN")).thenReturn(Optional.empty());

        mvc.perform(get("/api/biomarkers/UNKNOWN/evolution"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("BIOMARKER_NOT_FOUND"))
                .andExpect(jsonPath("$.message").value("No se encontró el biomarcador."));

        verify(service).findEvolution(1L, "UNKNOWN");
    }

    @Test
    void returnsBadRequestWhenTheServiceRejectsTheCode() throws Exception {
        when(service.findEvolution(1L, "INVALID"))
                .thenThrow(new IllegalArgumentException("invalid biomarker code"));

        mvc.perform(get("/api/biomarkers/INVALID/evolution"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
    }

    private static BiomarkerDefinition glucose() {
        return new BiomarkerDefinition("GLUCOSE_SERUM_PLASMA", "Glucosa", "http://loinc.org",
                "2345-7", "2.83", "Glucose [Mass/volume] in Serum or Plasma", "MCnc",
                "Ser/Plas", "Qn", null, true, List.of("Glucemia", "Glucosa en sangre"),
                List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
    }

    private static BiomarkerMeasurement eligibleMeasurement(long resultId, long analysisId, LocalDate date,
                                                             String originalName) {
        AnalysisResult result = new AnalysisResult(resultId, analysisId, 0, originalName, "92",
                AnalysisValueType.NUMERIC, "mg/dl", new ReferenceRange("70", "100", "70 - 100 mg/dL"),
                ResultClassification.WITHIN_RANGE,
                ClassificationReason.VALUE_WITHIN_RANGE, BiomarkerAssociation.matched(
                AssociationReason.NORMALIZED_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA"));
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(analysisId + 100,
                "laboratorio.pdf", "application/pdf", 4L, "hash", Instant.parse("2026-10-01T12:00:00Z"));
        return new BiomarkerMeasurement(date, result, document, new BigDecimal("92"), "mg/dL",
                MeasurementPlot.eligible("GLUCOSE_SERUM_PLASMA|mg/dL"));
    }

    private static BiomarkerMeasurement boundedMeasurement(long resultId, long analysisId, LocalDate date,
                                                            String originalName) {
        AnalysisResult result = new AnalysisResult(resultId, analysisId, 0, originalName, "<100",
                AnalysisValueType.NUMERIC_BOUND, "mg/dl",
                new ReferenceRange("70", "100", "70 - 100 mg/dL"), ResultClassification.UNCLASSIFIED,
                ClassificationReason.BOUNDED_VALUE, BiomarkerAssociation.matched(
                AssociationReason.NORMALIZED_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA"));
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(analysisId + 100,
                "laboratorio.pdf", "application/pdf", 4L, "hash", Instant.parse("2026-10-01T12:00:00Z"));
        return new BiomarkerMeasurement(date, result, document, null, "mg/dL",
                MeasurementPlot.ineligible(PlotExclusionReason.BOUNDED_VALUE));
    }
}
