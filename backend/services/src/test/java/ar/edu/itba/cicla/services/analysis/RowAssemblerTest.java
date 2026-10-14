package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.services.analysis.RowAssembler.Row;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.LabReportFixture;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.List;
import java.util.stream.Stream;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RowAssemblerTest {
    static Stream<LabReportFixture> reports() {
        return LabReportFixtures.all().stream();
    }

    @ParameterizedTest
    @MethodSource("reports")
    void assemblesEveryExpectedNameAndValueInOrder(LabReportFixture report) throws IOException {
        List<String> expected = report.expectedResults().stream()
                .map(result -> result.originalName() + " = " + result.value()).toList();

        List<String> actual = rows(report).stream().map(row -> row.name() + " = " + row.value()).toList();

        assertEquals(String.join("\n", expected), String.join("\n", actual), report.fileName());
    }

    @ParameterizedTest
    @MethodSource("reports")
    void discardsRowsThatAreNotBloodResults(LabReportFixture report) throws IOException {
        List<String> names = rows(report).stream().map(Row::name).toList();

        for (String discarded : report.discardedNames()) {
            assertTrue(!names.contains(discarded), () -> "No debía extraerse: " + discarded);
        }
    }

    // Un estudio en prosa, como una ecografía, tiene números dentro del texto pero ninguna tabla.
    @Test
    void reportsWithoutATableProduceNoRows() throws IOException {
        byte[] pdf = narrativeReport(
                "ECOGRAFIA GINECOLOGICA TRANSVAGINAL",
                "Cuerpo uterino de forma y tamaño normales, mide 61 mm x 39 mm x 52 mm.",
                "Endometrio de 12 mm de espesor máximo.",
                "Ovario derecho de 23 x 15 x 22 mm. Vol: 4.35 cc.",
                "Fecha: 15/03/2026");

        assertTrue(RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(pdf))).isEmpty());
    }

    @Test
    void blankDocumentsProduceNoRows() throws IOException {
        assertTrue(RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(TestPdfs.onePage())))
                .isEmpty());
    }

    private static byte[] narrativeReport(String... lines) throws IOException {
        try (PDDocument document = new PDDocument(); ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            PDPage page = new PDPage(PDRectangle.A4);
            document.addPage(page);
            try (PDPageContentStream content = new PDPageContentStream(document, page)) {
                for (int i = 0; i < lines.length; i++) {
                    content.beginText();
                    content.setFont(new PDType1Font(Standard14Fonts.FontName.HELVETICA), 10);
                    content.newLineAtOffset(50, 750 - i * 14);
                    content.showText(lines[i]);
                    content.endText();
                }
            }
            document.save(output);
            return output.toByteArray();
        }
    }

    private static List<Row> rows(LabReportFixture report) throws IOException {
        return RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(report.content())));
    }
}
