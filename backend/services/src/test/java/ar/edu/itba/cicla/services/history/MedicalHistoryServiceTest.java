package ar.edu.itba.cicla.services.history;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.model.history.MedicalHistoryCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class MedicalHistoryServiceTest {
    private final ContraceptiveService contraceptives = mock(ContraceptiveService.class);
    private final PeriodDao periods = mock(PeriodDao.class);
    private final SymptomDao symptoms = mock(SymptomDao.class);
    private final BloodAnalysisDao analyses = mock(BloodAnalysisDao.class);
    private final OtherStudyDao otherStudies = mock(OtherStudyDao.class);
    private final BiomarkerCatalogDao biomarkerCatalog = mock(BiomarkerCatalogDao.class);
    private final MedicalHistoryServiceImpl service = new MedicalHistoryServiceImpl(
            contraceptives, periods, symptoms, analyses, otherStudies, biomarkerCatalog,
            mock(ar.edu.itba.cicla.interfaces.history.StudyPageService.class));

    @Test
    void assemblesFiltersAndOrdersTheReadModelOnTheBackend() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of(
                period(4, "2026-09-20"), period(3, "2026-09-15"), period(2, "2026-09-10")));
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of(
                symptom(1, "2026-09-20", " CANSANCIO "),
                symptom(2, "2026-09-20", "cansancio"),
                symptom(3, "2026-09-21", "Cansancio"),
                symptom(4, "2026-09-21", "Dolor abdominal")));
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                analysis(2, "2026-09-05", "11,5", "g/dL"),
                analysis(3, "2026-09-25", "12", "g/dL")));
        when(biomarkerCatalog.findByCodes(Set.of("HGB"))).thenReturn(Map.of("HGB", hemoglobin()));
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                study(10, "2026-09-26", StudyCategory.ULTRASOUND)));

        MedicalHistory result = service.get(42L, new MedicalHistoryQuery(
                LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-30"),
                Set.of(MedicalHistoryCategory.BLOOD_ANALYSIS,
                        MedicalHistoryCategory.ULTRASOUND)));

        assertNull(result.currentContraceptive());
        assertEquals(List.of(4L, 3L, 2L), result.menstruations().stream()
                .map(item -> item.period().id()).toList());
        assertEquals(List.of("CANSANCIO", "Dolor abdominal"),
                result.menstruations().getFirst().frequencies().stream()
                        .map(frequency -> frequency.symptom()).toList());
        assertEquals(List.of(2, 1), result.menstruations().getFirst().frequencies().stream()
                .map(frequency -> frequency.days()).toList());
        assertEquals(List.of(MedicalHistory.Study.Type.OTHER_STUDY,
                        MedicalHistory.Study.Type.BLOOD_ANALYSIS,
                        MedicalHistory.Study.Type.BLOOD_ANALYSIS),
                result.studies().stream().map(MedicalHistory.Study::type).toList());
        assertEquals(List.of(LocalDate.parse("2026-09-26"), LocalDate.parse("2026-09-25"),
                        LocalDate.parse("2026-09-05")),
                result.studies().stream().map(MedicalHistory.Study::date).toList());
        assertEquals(1, result.biomarkers().size());
        assertEquals("HGB", result.biomarkers().getFirst().code());
        assertEquals(2, result.biomarkers().getFirst().count());
        assertEquals(List.of(11.5, 12.0), result.biomarkers().getFirst().trend());
        verify(symptoms).findForPeriods(42L, List.of(4L, 3L, 2L));
        var query = new MedicalHistoryQuery(LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-30"),
                Set.of(MedicalHistoryCategory.BLOOD_ANALYSIS, MedicalHistoryCategory.ULTRASOUND));
        verify(periods).findRecentForHistory(42L, query, 3);
        verify(analyses).findConfirmedForHistory(42L, query);
        verify(otherStudies).findForHistory(42L, query);
        verify(biomarkerCatalog).findByCodes(Set.of("HGB"));
        verify(biomarkerCatalog, never()).findByCode(anyString());
    }

    @ParameterizedTest
    @ValueSource(booleans = {true, false})
    void keepsHistoricalMeasurementsWhenTheCatalogDefinitionIsMissingOrInactive(boolean missing) {
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(analysis(1, "2026-09-05", "12", "g/dL")));
        var d = hemoglobin();
        var inactive = new BiomarkerDefinition(d.code(), d.displayName(), d.terminologySystem(),
                d.loincCode(), d.loincVersion(), d.loincName(), d.property(), d.system(), d.scale(),
                d.method(), false, d.aliases(), d.units());
        when(biomarkerCatalog.findByCodes(Set.of("HGB")))
                .thenReturn(missing ? Map.of() : Map.of("HGB", inactive));

        var result = service.get(42L, MedicalHistoryQuery.all());

        assertEquals(1, result.biomarkers().size());
        assertEquals(1, result.biomarkers().getFirst().count());
        assertEquals(List.of(), result.biomarkers().getFirst().trend());
        assertEquals("12", result.biomarkers().getFirst().latest().value());
    }

    @Test
    void studyTypesDoNotFilterBiomarkersOrPeriods() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of(period(1, "2026-09-10")));
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of());
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                analysis(2, "2026-09-05", "12", "g/dL")));
        when(biomarkerCatalog.findByCodes(Set.of("HGB"))).thenReturn(Map.of("HGB", hemoglobin()));
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                study(10, "2026-09-26", StudyCategory.ULTRASOUND)));

        var result = service.get(42L, new MedicalHistoryQuery(
                LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-30"),
                Set.of(MedicalHistoryCategory.ULTRASOUND)));

        assertEquals(List.of(10L), result.studies().stream()
                .map(item -> item.otherStudy().id()).toList());
        assertEquals(1, result.menstruations().size());
        assertEquals(1, result.biomarkers().getFirst().count());
        assertEquals(List.of(12.0), result.biomarkers().getFirst().trend());
    }

    @Test
    void usesCanonicalNumbersUnitsAndEligibilityForBiomarkerTrends() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of());
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of());
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                analysis(1, "2026-09-01", "1.234,5", AnalysisValueType.NUMERIC, "mg/dL"),
                analysis(2, "2026-09-02", "<2.000", AnalysisValueType.NUMERIC_BOUND, "mg/dL"),
                analysis(3, "2026-09-03", "Negativo", AnalysisValueType.QUALITATIVE, "mg/dL"),
                analysis(4, "2026-09-04", "5.1", AnalysisValueType.NUMERIC, "mmol/L"),
                analysis(5, "2026-09-05", "4.500.000", AnalysisValueType.NUMERIC, "mg/dl")));
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of());
        when(biomarkerCatalog.findByCodes(Set.of("HGB"))).thenReturn(Map.of("HGB", new BiomarkerDefinition(
                "HGB", "Hemoglobina", "http://loinc.org", null, null, null,
                null, null, null, null, true, List.of("Hemoglobina"), List.of(
                new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL"),
                new BiomarkerUnit("mg/dl", "mg/dL", "mg/dL")))));

        MedicalHistory result = service.get(42L, MedicalHistoryQuery.all());

        assertEquals(5, result.biomarkers().getFirst().count());
        assertEquals(List.of(1234.5, 4500000.0), result.biomarkers().getFirst().trend());
    }

    @Test
    void includesPeriodsThatOverlapTheRequestedDate() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of(period(1, "2026-08-30")));
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of());
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of());
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of());

        var result = service.get(42L, new MedicalHistoryQuery(
                LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-01"), Set.of()));

        assertEquals(List.of(1L), result.menstruations().stream()
                .map(item -> item.period().id()).toList());
    }

    @Test
    void includesUndatedLegacyStudiesLastWhenNoDateRangeIsRequested() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of());
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of());
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of());
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                study(10, null, null),
                study(11, "2026-09-27", StudyCategory.MAMMOGRAPHY),
                study(12, null, StudyCategory.ULTRASOUND)));

        var result = service.get(42L, MedicalHistoryQuery.all());

        assertEquals(List.of(11L, 12L, 10L), result.studies().stream()
                .map(item -> item.otherStudy().id()).toList());
        assertEquals(LocalDate.parse("2026-09-27"), result.studies().get(0).date());
        assertNull(result.studies().get(1).date());
        assertNull(result.studies().get(2).date());
    }

    @Test
    void excludesUndatedLegacyStudiesWhenADateRangeIsRequested() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of());
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of());
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of());
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                study(11, "2026-09-27", StudyCategory.MAMMOGRAPHY)));

        var result = service.get(42L, new MedicalHistoryQuery(
                LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-30"), Set.of()));

        assertEquals(List.of(11L), result.studies().stream()
                .map(item -> item.otherStudy().id()).toList());
    }

    @Test
    void excludesStudiesWithUnknownCategoryWhenACategoryFilterIsRequested() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.findRecentForHistory(eq(42L), any(MedicalHistoryQuery.class), eq(3))).thenReturn(List.of());
        when(symptoms.findForPeriods(eq(42L), anyList())).thenReturn(List.of());
        when(analyses.findConfirmedForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of());
        when(otherStudies.findForHistory(eq(42L), any(MedicalHistoryQuery.class))).thenReturn(List.of(
                study(11, "2026-09-27", StudyCategory.MAMMOGRAPHY)));

        var result = service.get(42L, new MedicalHistoryQuery(
                null, null, Set.of(MedicalHistoryCategory.MAMMOGRAPHY)));

        assertEquals(List.of(11L), result.studies().stream()
                .map(item -> item.otherStudy().id()).toList());
    }

    private static MenstrualPeriod period(long id, String date) {
        return new MenstrualPeriod(id, 42L, LocalDate.parse(date), 5);
    }

    private static SymptomRecord symptom(long id, String date, String text) {
        return new SymptomRecord(id, 42L, LocalDate.parse(date), text);
    }

    private static BloodAnalysis analysis(long id, String date, String value, String unit) {
        return analysis(id, date, value, AnalysisValueType.NUMERIC, unit);
    }

    private static BloodAnalysis analysis(long id, String date, String value,
                                          AnalysisValueType valueType, String unit) {
        Instant now = Instant.parse("2026-10-01T10:00:00Z");
        var document = new AnalysisDocumentMetadata(id, "analysis.pdf", "application/pdf",
                100, "hash", now);
        var result = new AnalysisResult(id * 10, id, 0, "Hemoglobina", value,
                valueType, unit, null, ResultClassification.UNCLASSIFIED,
                BiomarkerAssociation.matched(AssociationReason.EXACT_ALIAS_AND_UNIT, "HGB"));
        return new BloodAnalysis(id, 42L, document, AnalysisStatus.CONFIRMED,
                ExtractionStatus.COMPLETED, LocalDate.parse(date), List.of(result), List.of(),
                now, now, now);
    }

    private static BiomarkerDefinition hemoglobin() {
        return new BiomarkerDefinition("HGB", "Hemoglobina", "http://loinc.org",
                null, null, null, null, null, null, null, true,
                List.of("Hemoglobina"), List.of(new BiomarkerUnit("g/dL", "g/dL", "g/dL")));
    }

    private static OtherStudy study(long id, String date, StudyCategory category) {
        Instant now = Instant.parse("2026-10-01T10:00:00Z");
        var document = new AnalysisDocumentMetadata(id, "study.pdf", "application/pdf",
                100, "hash", now);
        return new OtherStudy(id, 42L, "Estudio", document, now,
                date == null ? null : LocalDate.parse(date), category);
    }
}
