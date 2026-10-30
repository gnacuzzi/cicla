package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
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
import ar.edu.itba.cicla.model.analysis.PlotEligibility;
import ar.edu.itba.cicla.model.analysis.PlotExclusionReason;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class BiomarkerServiceTest {
    @Test
    void returnsActiveBiomarkerEvolutionInPersistenceOrder() {
        BloodAnalysisDao analysisDao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalogDao = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition biomarker = glucose(true);
        BiomarkerMeasurement older = measurement(31L, 11L, LocalDate.of(2026, 9, 1));
        BiomarkerMeasurement newer = measurement(32L, 12L, LocalDate.of(2026, 10, 1));
        when(catalogDao.findByCode("GLUCOSE_SERUM_PLASMA")).thenReturn(Optional.of(biomarker));
        when(analysisDao.findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA"))
                .thenReturn(List.of(older, newer));

        BiomarkerEvolution evolution = new BiomarkerServiceImpl(analysisDao, catalogDao)
                .findEvolution(7L, "GLUCOSE_SERUM_PLASMA").orElseThrow();

        assertSame(biomarker, evolution.biomarker());
        assertEquals(List.of(31L, 32L), evolution.measurements().stream()
                .map(measurement -> measurement.result().id()).toList());
        evolution.measurements().forEach(measurement -> {
            assertEquals(new BigDecimal("92"), measurement.numericValue());
            assertEquals("mg/dL", measurement.normalizedUnit());
            assertEquals(PlotEligibility.ELIGIBLE, measurement.plot().eligibility());
            assertEquals("GLUCOSE_SERUM_PLASMA|mg/dL", measurement.plot().seriesKey());
            assertNull(measurement.plot().exclusionReason());
        });
        assertThrows(UnsupportedOperationException.class, () -> evolution.measurements().add(older));
        verify(catalogDao).findByCode("GLUCOSE_SERUM_PLASMA");
        verify(analysisDao).findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA");
    }

    @Test
    void keepsNonComparableMeasurementsAndExplainsWhyTheyCannotBePlotted() {
        BloodAnalysisDao analysisDao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalogDao = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition biomarker = glucose(true);
        List<BiomarkerMeasurement> measurements = List.of(
                measurement(31L, 11L, null, "92", AnalysisValueType.NUMERIC, "mg/dL",
                        ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE),
                measurement(32L, 12L, LocalDate.of(2026, 9, 2), "<100",
                        AnalysisValueType.NUMERIC_BOUND, "mg/dL", ResultClassification.UNCLASSIFIED,
                        ClassificationReason.BOUNDED_VALUE),
                measurement(33L, 13L, LocalDate.of(2026, 9, 3), "Negativo",
                        AnalysisValueType.QUALITATIVE, "mg/dL", ResultClassification.UNCLASSIFIED,
                        ClassificationReason.NON_NUMERIC_VALUE),
                measurement(34L, 14L, LocalDate.of(2026, 9, 4), "sin dato",
                        AnalysisValueType.NUMERIC, "mg/dL", ResultClassification.UNCLASSIFIED,
                        ClassificationReason.UNPARSABLE_VALUE),
                measurement(35L, 15L, LocalDate.of(2026, 9, 5), "92",
                        AnalysisValueType.NUMERIC, null, ResultClassification.WITHIN_RANGE,
                        ClassificationReason.VALUE_WITHIN_RANGE),
                measurement(36L, 16L, LocalDate.of(2026, 9, 6), "5.1",
                        AnalysisValueType.NUMERIC, "mmol/L", ResultClassification.WITHIN_RANGE,
                        ClassificationReason.VALUE_WITHIN_RANGE));
        when(catalogDao.findByCode("GLUCOSE_SERUM_PLASMA")).thenReturn(Optional.of(biomarker));
        when(analysisDao.findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA"))
                .thenReturn(measurements);

        BiomarkerEvolution evolution = new BiomarkerServiceImpl(analysisDao, catalogDao)
                .findEvolution(7L, "GLUCOSE_SERUM_PLASMA").orElseThrow();

        assertEquals(6, evolution.measurements().size());
        assertEquals(List.of(
                        PlotExclusionReason.MISSING_ANALYSIS_DATE,
                        PlotExclusionReason.BOUNDED_VALUE,
                        PlotExclusionReason.NON_NUMERIC_VALUE,
                        PlotExclusionReason.INVALID_NUMERIC_VALUE,
                        PlotExclusionReason.MISSING_UNIT,
                        PlotExclusionReason.UNSUPPORTED_UNIT),
                evolution.measurements().stream()
                        .map(measurement -> measurement.plot().exclusionReason()).toList());
        evolution.measurements().forEach(measurement -> {
            assertEquals(PlotEligibility.INELIGIBLE, measurement.plot().eligibility());
            assertNull(measurement.plot().seriesKey());
        });
        assertEquals(new BigDecimal("92"), evolution.measurements().get(0).numericValue());
        assertEquals("mg/dL", evolution.measurements().get(0).normalizedUnit());
        assertNull(evolution.measurements().get(1).numericValue());
        assertEquals("mg/dL", evolution.measurements().get(1).normalizedUnit());
        assertEquals(new BigDecimal("92"), evolution.measurements().get(4).numericValue());
        assertNull(evolution.measurements().get(4).normalizedUnit());
        assertEquals(new BigDecimal("5.1"), evolution.measurements().get(5).numericValue());
        assertNull(evolution.measurements().get(5).normalizedUnit());
    }

    @Test
    void normalizesDecimalCommaAndUnitAliasesForComparableMeasurements() {
        BloodAnalysisDao analysisDao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalogDao = mock(BiomarkerCatalogDao.class);
        BiomarkerMeasurement decimalComma = measurement(31L, 11L, LocalDate.of(2026, 9, 1),
                "1.234,5", AnalysisValueType.NUMERIC, " mg / dL ",
                ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE);
        BiomarkerMeasurement thousands = measurement(32L, 12L, LocalDate.of(2026, 9, 2),
                "4.500.000", AnalysisValueType.NUMERIC, "mg/dl",
                ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE);
        when(catalogDao.findByCode("GLUCOSE_SERUM_PLASMA")).thenReturn(Optional.of(glucose(true)));
        when(analysisDao.findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA"))
                .thenReturn(List.of(decimalComma, thousands));

        List<BiomarkerMeasurement> comparable = new BiomarkerServiceImpl(analysisDao, catalogDao)
                .findEvolution(7L, "GLUCOSE_SERUM_PLASMA").orElseThrow().measurements();

        assertEquals(List.of(new BigDecimal("1234.5"), new BigDecimal("4500000")),
                comparable.stream().map(BiomarkerMeasurement::numericValue).toList());
        comparable.forEach(measurement -> {
            assertEquals("mg/dL", measurement.normalizedUnit());
            assertEquals(PlotEligibility.ELIGIBLE, measurement.plot().eligibility());
            assertEquals("GLUCOSE_SERUM_PLASMA|mg/dL", measurement.plot().seriesKey());
        });
    }

    @Test
    void returnsAnEvolutionWithNoMeasurements() {
        BloodAnalysisDao analysisDao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalogDao = mock(BiomarkerCatalogDao.class);
        when(catalogDao.findByCode("GLUCOSE_SERUM_PLASMA")).thenReturn(Optional.of(glucose(true)));
        when(analysisDao.findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA"))
                .thenReturn(List.of());

        BiomarkerEvolution evolution = new BiomarkerServiceImpl(analysisDao, catalogDao)
                .findEvolution(7L, "GLUCOSE_SERUM_PLASMA").orElseThrow();

        assertEquals(List.of(), evolution.measurements());
    }

    @Test
    void hidesUnknownAndInactiveBiomarkersWithoutLoadingMeasurements() {
        BloodAnalysisDao analysisDao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalogDao = mock(BiomarkerCatalogDao.class);
        when(catalogDao.findByCode("UNKNOWN")).thenReturn(Optional.empty());
        when(catalogDao.findByCode("GLUCOSE_SERUM_PLASMA")).thenReturn(Optional.of(glucose(false)));
        BiomarkerServiceImpl service = new BiomarkerServiceImpl(analysisDao, catalogDao);

        assertEquals(Optional.empty(), service.findEvolution(7L, "UNKNOWN"));
        assertEquals(Optional.empty(), service.findEvolution(7L, "GLUCOSE_SERUM_PLASMA"));

        verify(analysisDao, never()).findMeasurementsByBiomarkerCode(7L, "UNKNOWN");
        verify(analysisDao, never()).findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA");
    }

    @Test
    void rejectsInvalidPatientAndBiomarkerCodesBeforeReadingTheCatalog() {
        BloodAnalysisDao analysisDao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalogDao = mock(BiomarkerCatalogDao.class);
        BiomarkerServiceImpl service = new BiomarkerServiceImpl(analysisDao, catalogDao);

        assertThrows(IllegalArgumentException.class,
                () -> service.findEvolution(0L, "GLUCOSE_SERUM_PLASMA"));
        assertThrows(IllegalArgumentException.class, () -> service.findEvolution(7L, null));
        assertThrows(IllegalArgumentException.class, () -> service.findEvolution(7L, " "));
        assertThrows(IllegalArgumentException.class, () -> service.findEvolution(7L, "A".repeat(81)));

        verifyNoInteractions(analysisDao, catalogDao);
    }

    private static BiomarkerDefinition glucose(boolean active) {
        return new BiomarkerDefinition("GLUCOSE_SERUM_PLASMA", "Glucosa", "http://loinc.org",
                "2345-7", "2.83", "Glucose [Mass/volume] in Serum or Plasma", "MCnc",
                "Ser/Plas", "Qn", null, active, List.of("Glucemia", "Glucosa"),
                List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL"),
                        new BiomarkerUnit("mg/dl", "mg/dL", "mg/dL"),
                        new BiomarkerUnit("mg / dL", "mg/dL", "mg/dL")));
    }

    private static BiomarkerMeasurement measurement(long resultId, long analysisId, LocalDate date) {
        return measurement(resultId, analysisId, date, "92", AnalysisValueType.NUMERIC, "mg/dL",
                ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE);
    }

    private static BiomarkerMeasurement measurement(long resultId, long analysisId, LocalDate date,
                                                     String value, AnalysisValueType valueType, String unit,
                                                     ResultClassification classification,
                                                     ClassificationReason classificationReason) {
        AnalysisResult result = new AnalysisResult(resultId, analysisId, 0, "Glucemia", value,
                valueType, unit, null, classification, classificationReason, BiomarkerAssociation.matched(
                AssociationReason.NORMALIZED_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA"));
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(analysisId + 100,
                "laboratorio.pdf", "application/pdf", 4L, "hash", Instant.parse("2026-10-01T12:00:00Z"));
        return new BiomarkerMeasurement(date, result, document);
    }
}
