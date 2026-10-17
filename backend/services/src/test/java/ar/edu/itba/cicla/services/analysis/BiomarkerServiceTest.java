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
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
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
        assertEquals(List.of(older, newer), evolution.measurements());
        assertThrows(UnsupportedOperationException.class, () -> evolution.measurements().add(older));
        verify(catalogDao).findByCode("GLUCOSE_SERUM_PLASMA");
        verify(analysisDao).findMeasurementsByBiomarkerCode(7L, "GLUCOSE_SERUM_PLASMA");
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
                List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
    }

    private static BiomarkerMeasurement measurement(long resultId, long analysisId, LocalDate date) {
        AnalysisResult result = new AnalysisResult(resultId, analysisId, 0, "Glucemia", "92",
                AnalysisValueType.NUMERIC, "mg/dL", null, ResultClassification.WITHIN_RANGE,
                ClassificationReason.VALUE_WITHIN_RANGE, BiomarkerAssociation.matched(
                AssociationReason.NORMALIZED_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA"));
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(analysisId + 100,
                "laboratorio.pdf", "application/pdf", 4L, "hash", Instant.parse("2026-10-01T12:00:00Z"));
        return new BiomarkerMeasurement(date, result, document);
    }
}
