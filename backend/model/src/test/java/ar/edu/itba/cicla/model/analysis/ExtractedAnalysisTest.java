package ar.edu.itba.cicla.model.analysis;

import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.Test;
import static ar.edu.itba.cicla.model.analysis.ExtractionIssueCode.DATE_NOT_EXTRACTED;
import static ar.edu.itba.cicla.model.analysis.ExtractionIssueCode.DATE_REVIEW_REQUIRED;
import static ar.edu.itba.cicla.model.analysis.ExtractionIssueCode.RANGE_NOT_EXTRACTED;
import static ar.edu.itba.cicla.model.analysis.ExtractionIssueCode.UNIT_NOT_EXTRACTED;
import static org.junit.jupiter.api.Assertions.*;

class ExtractedAnalysisTest {
    private static final LocalDate DATE = LocalDate.of(2026, 3, 15);
    private static final ReferenceRange RANGE = new ReferenceRange("70", "99", "70-99");

    @Test
    void isCompletedWhenNothingIsMissing() {
        var extraction = ExtractedAnalysis.of(DATE, false,
                List.of(result(0, AnalysisValueType.NUMERIC, "mg/dL", RANGE)));

        assertEquals(ExtractionStatus.COMPLETED, extraction.status());
        assertTrue(extraction.issues().isEmpty());
    }

    @Test
    void flagsNumericResultsWithoutUnitOrRangeAndAMissingDate() {
        var extraction = ExtractedAnalysis.of(null, false, List.of(
                result(0, AnalysisValueType.NUMERIC, null, RANGE),
                result(1, AnalysisValueType.NUMERIC_BOUND, "UI/ml", null)));

        assertEquals(ExtractionStatus.PARTIAL, extraction.status());
        assertEquals(List.of(ExtractionIssue.forAnalysis(DATE_NOT_EXTRACTED),
                ExtractionIssue.forResult(0, UNIT_NOT_EXTRACTED),
                ExtractionIssue.forResult(1, RANGE_NOT_EXTRACTED)), extraction.issues());
    }

    // Es habitual que el documento no informe unidad ni rango de un resultado cualitativo (contrato, sección 3.4).
    @Test
    void doesNotFlagQualitativeResultsWithoutUnitOrRange() {
        var extraction = ExtractedAnalysis.of(DATE, false,
                List.of(result(0, AnalysisValueType.QUALITATIVE, null, null)));

        assertEquals(ExtractionStatus.COMPLETED, extraction.status());
        assertTrue(extraction.issues().isEmpty());
    }

    @Test
    void failsWithoutResults() {
        assertEquals(ExtractedAnalysis.failed(), ExtractedAnalysis.of(DATE, false, List.of()));
    }

    @Test
    void asksToReviewADateChosenAmongSeveralCandidates() {
        var extraction = ExtractedAnalysis.of(DATE, true,
                List.of(result(0, AnalysisValueType.NUMERIC, "mg/dL", RANGE)));

        assertEquals(ExtractionStatus.PARTIAL, extraction.status());
        assertEquals(List.of(ExtractionIssue.forAnalysis(DATE_REVIEW_REQUIRED)), extraction.issues());
    }

    @Test
    void rejectsIssuesForResultsThatWereNotExtracted() {
        List<NewAnalysisResult> results = List.of(result(0, AnalysisValueType.NUMERIC, null, null));
        List<ExtractionIssue> issues = List.of(ExtractionIssue.forResult(3, UNIT_NOT_EXTRACTED));

        assertThrows(IllegalArgumentException.class,
                () -> new ExtractedAnalysis(DATE, ExtractionStatus.PARTIAL, results, issues));
    }

    @Test
    void issuesAboutTheDateHaveNoResultAndIssuesAboutAResultNeedOne() {
        assertThrows(IllegalArgumentException.class, () -> new ExtractionIssue(0, DATE_REVIEW_REQUIRED));
        assertThrows(IllegalArgumentException.class, () -> new ExtractionIssue(null, RANGE_NOT_EXTRACTED));
        assertThrows(IllegalArgumentException.class, () -> new ExtractionIssue(-1, UNIT_NOT_EXTRACTED));
    }

    private static NewAnalysisResult result(int position, AnalysisValueType type, String unit, ReferenceRange range) {
        return new NewAnalysisResult(position, "Resultado " + position, "1", type, unit, range,
                ResultClassification.UNCLASSIFIED);
    }
}
