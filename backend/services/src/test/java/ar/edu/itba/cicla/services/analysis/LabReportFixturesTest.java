package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.ExpectedResult;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.LabReportFixture;
import java.io.IOException;
import java.util.stream.Stream;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.text.PDFTextStripper;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Comprueba que los informes sintéticos se comporten como los reales y que sus resultados esperados
 * sigan correspondiendo al contenido de cada PDF.
 */
class LabReportFixturesTest {
    static Stream<LabReportFixture> reports() {
        return LabReportFixtures.all().stream();
    }

    @ParameterizedTest
    @MethodSource("reports")
    void validatorAcceptsReport(LabReportFixture report) {
        assertDoesNotThrow(() -> PdfDocumentValidator.validate(
                new NewAnalysisDocument(report.fileName(), "application/pdf", report.content())));
    }

    @ParameterizedTest
    @MethodSource("reports")
    void reportOpensWithoutPasswordAndKeepsItsProtection(LabReportFixture report) throws IOException {
        try (PDDocument pdf = Loader.loadPDF(report.content())) {
            assertEquals(report.ownerPasswordProtected(), pdf.isEncrypted());
            assertEquals(!report.ownerPasswordProtected(), pdf.getCurrentAccessPermission().canModify());
            assertEquals(report.pages(), pdf.getNumberOfPages());
        }
    }

    @ParameterizedTest
    @MethodSource("reports")
    void textContainsEveryExpectedResult(LabReportFixture report) throws IOException {
        String text;
        try (PDDocument pdf = Loader.loadPDF(report.content())) {
            PDFTextStripper stripper = new PDFTextStripper();
            stripper.setSortByPosition(true);
            text = stripper.getText(pdf);
        }
        assertFalse(report.expectedResults().isEmpty());
        for (ExpectedResult expected : report.expectedResults()) {
            assertTrue(text.contains(expected.value()), () -> "Falta el valor de " + expected.originalName());
            for (String line : expected.referenceLines()) {
                assertTrue(text.contains(line), () -> "Falta el rango de " + expected.originalName() + ": " + line);
            }
        }
        // Las filas descartadas tienen que estar en el documento para que su exclusión se pueda probar.
        for (String discarded : report.discardedNames()) {
            assertTrue(text.contains(discarded), () -> "Falta la fila descartada " + discarded);
        }
    }
}
