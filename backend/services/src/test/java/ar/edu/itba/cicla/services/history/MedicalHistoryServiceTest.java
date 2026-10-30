package ar.edu.itba.cicla.services.history;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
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
import java.util.Optional;
import java.util.Set;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class MedicalHistoryServiceTest {
    private final ContraceptiveService contraceptives = mock(ContraceptiveService.class);
    private final PeriodService periods = mock(PeriodService.class);
    private final SymptomService symptoms = mock(SymptomService.class);
    private final BloodAnalysisService analyses = mock(BloodAnalysisService.class);
    private final OtherStudyService otherStudies = mock(OtherStudyService.class);
    private final MedicalHistoryServiceImpl service = new MedicalHistoryServiceImpl(
            contraceptives, periods, symptoms, analyses, otherStudies);

    @Test
    void assemblesFiltersAndOrdersTheReadModelOnTheBackend() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.list(42L)).thenReturn(List.of(
                period(1, "2026-08-30"), period(2, "2026-09-10"),
                period(3, "2026-09-15"), period(4, "2026-09-20"),
                period(5, "2026-10-01")));
        when(symptoms.list(42L, null)).thenReturn(List.of(
                symptom(1, "2026-09-20", " CANSANCIO "),
                symptom(2, "2026-09-20", "cansancio"),
                symptom(3, "2026-09-21", "Cansancio"),
                symptom(4, "2026-09-21", "Dolor abdominal")));
        when(analyses.listConfirmed(42L)).thenReturn(List.of(
                analysis(1, "2026-08-31", "11", "g/dL"),
                analysis(2, "2026-09-05", "11,5", "g/dL"),
                analysis(3, "2026-09-25", "12", "g/dL")));
        when(otherStudies.findByPatientId(42L)).thenReturn(List.of(
                study(10, "2026-09-26", StudyCategory.ULTRASOUND),
                study(11, "2026-09-27", StudyCategory.MAMMOGRAPHY)));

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
        verify(symptoms).list(42L, null);
    }

    @Test
    void studyTypesDoNotFilterBiomarkersOrPeriods() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.list(42L)).thenReturn(List.of(period(1, "2026-09-10")));
        when(symptoms.list(42L, null)).thenReturn(List.of());
        when(analyses.listConfirmed(42L)).thenReturn(List.of(
                analysis(1, "2026-08-31", "11", "g/dL"),
                analysis(2, "2026-09-05", "12", "g/dL")));
        when(otherStudies.findByPatientId(42L)).thenReturn(List.of(
                study(10, "2026-09-26", StudyCategory.ULTRASOUND),
                study(11, "2026-09-27", StudyCategory.MAMMOGRAPHY)));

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
    void includesPeriodsThatOverlapTheRequestedDate() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.list(42L)).thenReturn(List.of(period(1, "2026-08-30")));
        when(symptoms.list(42L, null)).thenReturn(List.of());
        when(analyses.listConfirmed(42L)).thenReturn(List.of());
        when(otherStudies.findByPatientId(42L)).thenReturn(List.of());

        var result = service.get(42L, new MedicalHistoryQuery(
                LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-01"), Set.of()));

        assertEquals(List.of(1L), result.menstruations().stream()
                .map(item -> item.period().id()).toList());
    }

    @Test
    void includesUndatedLegacyStudiesLastWhenNoDateRangeIsRequested() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.list(42L)).thenReturn(List.of());
        when(symptoms.list(42L, null)).thenReturn(List.of());
        when(analyses.listConfirmed(42L)).thenReturn(List.of());
        when(otherStudies.findByPatientId(42L)).thenReturn(List.of(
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
        when(periods.list(42L)).thenReturn(List.of());
        when(symptoms.list(42L, null)).thenReturn(List.of());
        when(analyses.listConfirmed(42L)).thenReturn(List.of());
        when(otherStudies.findByPatientId(42L)).thenReturn(List.of(
                study(10, null, null),
                study(11, "2026-09-27", StudyCategory.MAMMOGRAPHY)));

        var result = service.get(42L, new MedicalHistoryQuery(
                LocalDate.parse("2026-09-01"), LocalDate.parse("2026-09-30"), Set.of()));

        assertEquals(List.of(11L), result.studies().stream()
                .map(item -> item.otherStudy().id()).toList());
    }

    @Test
    void excludesStudiesWithUnknownCategoryWhenACategoryFilterIsRequested() {
        when(contraceptives.current(42L)).thenReturn(Optional.empty());
        when(periods.list(42L)).thenReturn(List.of());
        when(symptoms.list(42L, null)).thenReturn(List.of());
        when(analyses.listConfirmed(42L)).thenReturn(List.of());
        when(otherStudies.findByPatientId(42L)).thenReturn(List.of(
                study(10, null, null),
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
        Instant now = Instant.parse("2026-10-01T10:00:00Z");
        var document = new AnalysisDocumentMetadata(id, "analysis.pdf", "application/pdf",
                100, "hash", now);
        var result = new AnalysisResult(id * 10, id, 0, "Hemoglobina", value,
                AnalysisValueType.NUMERIC, unit, null, ResultClassification.UNCLASSIFIED,
                BiomarkerAssociation.matched(AssociationReason.EXACT_ALIAS_AND_UNIT, "HGB"));
        return new BloodAnalysis(id, 42L, document, AnalysisStatus.CONFIRMED,
                ExtractionStatus.COMPLETED, LocalDate.parse(date), List.of(result), List.of(),
                now, now, now);
    }

    private static OtherStudy study(long id, String date, StudyCategory category) {
        Instant now = Instant.parse("2026-10-01T10:00:00Z");
        var document = new AnalysisDocumentMetadata(id, "study.pdf", "application/pdf",
                100, "hash", now);
        return new OtherStudy(id, 42L, "Estudio", document, now,
                date == null ? null : LocalDate.parse(date), category);
    }
}
