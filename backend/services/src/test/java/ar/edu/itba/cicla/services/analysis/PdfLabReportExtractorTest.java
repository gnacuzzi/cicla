package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Kind;
import ar.edu.itba.cicla.services.analysis.RowAssembler.Row;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.LabReportFixture;
import java.io.UncheckedIOException;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.stream.IntStream;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PdfLabReportExtractorTest {
    private final PdfLabReportExtractor extractor =
            new PdfLabReportExtractor(Clock.fixed(Instant.parse("2026-10-14T12:00:00Z"), ZoneOffset.UTC),
                    PdfProcessingLimits.DEFAULT);

    static Stream<LabReportFixture> reports() {
        return LabReportFixtures.all().stream();
    }

    @ParameterizedTest
    @MethodSource("reports")
    void extractsEveryExpectedNameAndValueInOrder(LabReportFixture report) {
        List<String> expected = report.expectedResults().stream()
                .map(result -> result.originalName() + " = " + result.value()).toList();

        List<String> actual = extractor.extract(report.content()).results().stream()
                .map(result -> result.originalName() + " = " + result.value()).toList();

        assertEquals(String.join("\n", expected), String.join("\n", actual), report.fileName());
    }

    @ParameterizedTest
    @MethodSource("reports")
    void keepsTheUnitOfEachResult(LabReportFixture report) {
        List<String> expected = report.expectedResults().stream()
                .map(result -> result.originalName() + " [" + result.unit() + "]").toList();

        List<String> actual = extractor.extract(report.content()).results().stream()
                .map(result -> result.originalName() + " [" + result.unit() + "]").toList();

        assertEquals(String.join("\n", expected), String.join("\n", actual), report.fileName());
    }

    @ParameterizedTest
    @MethodSource("reports")
    void keepsTheOriginalTextOfEachReferenceRange(LabReportFixture report) {
        List<String> expected = report.expectedResults().stream()
                .map(result -> result.originalName() + " <" + String.join("\n", result.referenceLines()) + ">")
                .toList();

        List<String> actual = extractor.extract(report.content()).results().stream()
                .map(result -> result.originalName() + " <"
                        + (result.referenceRange() == null ? "" : result.referenceRange().originalText()) + ">")
                .toList();

        assertEquals(String.join("\n", expected), String.join("\n", actual), report.fileName());
    }

    @Test
    void decomposesSimpleRangesAndKeepsConditionedOnesAsText() {
        List<NewAnalysisResult> results = extractor.extract(LabReportFixtures.COMPLETE_CHECKUP.content()).results();

        assertEquals(new ReferenceRange("11,2", "15,7", "11,2-15,7"), rangeOf(results, "Hemoglobina (2)"));
        assertEquals(new ReferenceRange(null, "4,5", "hasta 4,5"),
                rangeOf(results, "Índice de Castelli (Col.Total/Col.HDL)"));
        assertEquals(new ReferenceRange(null, null, "Hombres: mayor a 40\nMujeres: mayor a 50\nSegún NCEP-ATPIII"),
                rangeOf(results, "HDL Colesterol"));
        assertNull(rangeOf(results, "Neutrofilos en cayado"));
    }

    @ParameterizedTest
    @MethodSource("reports")
    void findsTheDateOfTheAnalysisAndLeavesResultsUnclassified(LabReportFixture report) {
        ExtractedAnalysis extraction = extractor.extract(report.content());

        assertEquals(report.analysisDate(), extraction.analysisDate(), report.fileName());
        for (NewAnalysisResult result : extraction.results()) {
            assertEquals(ResultClassification.UNCLASSIFIED, result.classification(), result.originalName());
        }
    }

    // Completa solo si no quedó nada para revisar: ni una fecha elegida por descarte ni un resultado
    // numérico sin unidad o sin rango (contrato, sección 9.2).
    @Test
    void isCompletedOnlyWhenNothingIsLeftToReview() {
        assertEquals(ExtractionStatus.COMPLETED, extractor.extract(LabReportFixtures.THYROID_PANEL.content()).status());
        assertEquals(ExtractionStatus.PARTIAL,
                extractor.extract(LabReportFixtures.COMPLETE_CHECKUP.content()).status());
        ExtractedAnalysis byElimination = extractor.extract(LabReportFixtures.RELATIVE_AND_ABSOLUTE_FORMULA.content());
        assertEquals(ExtractionStatus.PARTIAL, byElimination.status());
        assertTrue(byElimination.issues()
                .contains(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_REVIEW_REQUIRED)));
    }

    // Un resultado numérico que el documento informa sin unidad (un índice) queda señalado igual
    // (contrato, sección 3.4); uno cualitativo, no.
    @Test
    void flagsWhatIsMissingForTheReview() {
        ExtractedAnalysis extraction = extractor.extract(LabReportFixtures.COMPLETE_CHECKUP.content());
        int hemoglobin = positionOf(extraction.results(), "Hemoglobina (2)");
        int castelli = positionOf(extraction.results(), "Índice de Castelli (Col.Total/Col.HDL)");
        int band = positionOf(extraction.results(), "Neutrofilos en cayado");
        int vdrl = positionOf(extraction.results(), "VDRL modificada (USR)");

        assertTrue(extraction.issues().stream().allMatch(issue -> issue.resultPosition() != null));
        assertFalse(extraction.issues().contains(
                ExtractionIssue.forResult(hemoglobin, ExtractionIssueCode.UNIT_NOT_EXTRACTED)));
        assertTrue(extraction.issues().contains(
                ExtractionIssue.forResult(castelli, ExtractionIssueCode.UNIT_NOT_EXTRACTED)));
        assertFalse(extraction.issues().contains(
                ExtractionIssue.forResult(hemoglobin, ExtractionIssueCode.RANGE_NOT_EXTRACTED)));
        assertTrue(extraction.issues().contains(
                ExtractionIssue.forResult(band, ExtractionIssueCode.RANGE_NOT_EXTRACTED)));
        assertTrue(extraction.issues().stream()
                .noneMatch(issue -> Integer.valueOf(vdrl).equals(issue.resultPosition())));
    }

    @ParameterizedTest
    @MethodSource("reports")
    void numbersResultsInDocumentOrderFromZero(LabReportFixture report) {
        List<Integer> positions = extractor.extract(report.content()).results().stream()
                .map(NewAnalysisResult::position).toList();

        assertEquals(IntStream.range(0, positions.size()).boxed().toList(), positions);
    }

    @Test
    void typesValuesByTheirShape() {
        List<NewAnalysisResult> results = extractor.extract(LabReportFixtures.COMPLETE_CHECKUP.content()).results();

        assertEquals(AnalysisValueType.NUMERIC, valueTypeOf(results, "Hemoglobina (2)"));
        assertEquals(AnalysisValueType.NUMERIC, valueTypeOf(results, "Neutrofilos en cayado: valor absoluto"));
        assertEquals(AnalysisValueType.QUALITATIVE, valueTypeOf(results, "VDRL modificada (USR)"));
    }

    // Un límite informado con símbolo o con palabras no es una medición exacta (contrato, sección 3.2).
    @Test
    void typesValuesWithAComparatorAsBounds() {
        List<NewAnalysisResult> checkup = extractor.extract(LabReportFixtures.COMPLETE_CHECKUP.content()).results();
        List<NewAnalysisResult> thyroid = extractor.extract(LabReportFixtures.THYROID_PANEL.content()).results();

        assertEquals(AnalysisValueType.NUMERIC_BOUND, valueTypeOf(checkup, "IFGe"));
        assertEquals(AnalysisValueType.NUMERIC_BOUND,
                valueTypeOf(thyroid, "AC-ANTI PEROXIDASA ULTRASENSIBLE- ATPO"));
    }

    // Un título se lee como un número para encontrar la columna, pero no es una medición graficable.
    @Test
    void typesTitersAsQualitative() {
        assertEquals(AnalysisValueType.QUALITATIVE,
                PdfLabReportExtractor.valueType(new Row(1, "FAN", "1:80", Kind.NUMBER, null, null)));
        assertEquals(AnalysisValueType.QUALITATIVE,
                PdfLabReportExtractor.valueType(new Row(1, "FAN", "Positivo 1:160", Kind.TEXT, null, null)));
    }

    @Test
    void documentsWithoutResultsFail() {
        assertEquals(ExtractedAnalysis.failed(), extractor.extract(TestPdfs.onePage()));
    }

    // BloodAnalysisServiceImpl trata la excepción como una extracción fallida sin rechazar el documento.
    @Test
    void unreadableDocumentsThrow() {
        assertThrows(UncheckedIOException.class,
                () -> extractor.extract("no es un PDF".getBytes(StandardCharsets.UTF_8)));
    }

    private static ReferenceRange rangeOf(List<NewAnalysisResult> results, String name) {
        return results.get(positionOf(results, name)).referenceRange();
    }

    private static int positionOf(List<NewAnalysisResult> results, String name) {
        return results.stream().filter(result -> result.originalName().equals(name)).findFirst().orElseThrow()
                .position();
    }

    private static AnalysisValueType valueTypeOf(List<NewAnalysisResult> results, String name) {
        List<NewAnalysisResult> matches = results.stream()
                .filter(result -> result.originalName().equals(name)).toList();
        assertTrue(matches.size() == 1, () -> "Se esperaba un único resultado " + name);
        return matches.getFirst().valueType();
    }
}
