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
    void keepsTheUnitReportedNextToEachValue(LabReportFixture report) throws IOException {
        List<String> expected = report.expectedResults().stream()
                .map(result -> result.originalName() + " [" + result.unit() + "]").toList();

        List<String> actual = rows(report).stream().map(row -> row.name() + " [" + row.unit() + "]").toList();

        assertEquals(String.join("\n", expected), String.join("\n", actual), report.fileName());
    }

    @ParameterizedTest
    @MethodSource("reports")
    void keepsTheReferenceRangeOfEachResultLineByLine(LabReportFixture report) throws IOException {
        List<String> expected = report.expectedResults().stream()
                .map(result -> result.originalName() + " <" + String.join(" / ", result.referenceLines()) + ">")
                .toList();

        List<String> actual = rows(report).stream()
                .map(row -> row.name() + " <" + (row.range() == null ? "" : row.range().replace("\n", " / ")) + ">")
                .toList();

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

    // Casos encontrados en informes reales de distintos laboratorios, reproducidos con datos inventados.

    @Test
    void ignoresIndentationWithNonBreakingSpacesAndNamesGenericLabelsFromTheirHeading() throws IOException {
        byte[] pdf = report(page(
                text(40, 200, "HEMOGRAMA", true), text(40, 220, "\u00a0\u00a0\u00a0HEMATOCRITO"),
                text(230, 220, "38,8"), text(300, 220, "%"), text(360, 220, "35,0 - 48,0 %"),
                text(40, 240, "RECUENTO DE PLAQUETAS", true), text(40, 252, "Método: de prueba", false, 6.5f),
                text(40, 264, "\u00a0\u00a0VALOR HALLADO"), text(230, 264, "265.000"), text(300, 264, "/mm3"),
                text(360, 264, "165000 - 396000 /mm3")));

        assertEquals(List.of("HEMATOCRITO = 38,8", "RECUENTO DE PLAQUETAS = 265.000"), namesAndValues(pdf));
    }

    @Test
    void acceptsAValueOutsideTheMainColumnWhenItsUnitFollows() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "UREMIA"), text(300, 200, "29"), text(335, 200, "mg/dL"), text(454, 200, "13-43"),
                text(28, 220, "URICEMIA"), text(300, 220, "4,10"), text(335, 220, "mg/dL"), text(454, 220, "2,40-5,70"),
                text(28, 240, "Creatininemia"), text(270, 240, "0,81"), text(300, 240, "mg/dL"),
                text(454, 240, "0,51-0,95"), text(28, 260, "Página"), text(90, 260, "1")));

        assertEquals(List.of("UREMIA = 29", "URICEMIA = 4,10", "Creatininemia = 0,81"), namesAndValues(pdf));
    }

    @Test
    void splitsAValueGluedToItsUnitAtTheExactCharacter() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "Neutrófilos Segmentados"), rightAligned(345, 200, "56 %"),
                text(28, 212, "Neutrófilos Cayados"), rightAligned(345, 212, "0%"),
                text(28, 224, "Linfocitos"), rightAligned(345, 224, "31 %"),
                text(28, 236, "Hemoglobina"), rightAligned(345, 236, "11.7 g/dl"), text(450, 236, "12.0-16.0")));

        assertEquals(List.of("Neutrófilos Segmentados = 56", "Neutrófilos Cayados = 0", "Linfocitos = 31",
                "Hemoglobina = 11.7"), namesAndValues(pdf));
    }

    // Una página con un único resultado textual no tiene números: usa la columna de la anterior.
    @Test
    void readsQualitativeResultsOnAPageWithoutNumbers() throws IOException {
        byte[] pdf = report(
                page(header(1, 2), text(28, 200, "GLUCEMIA"), rightAligned(319, 200, "88"),
                        text(335, 200, "mg/dL"), text(454, 200, "70-99")),
                page(header(2, 2), text(28, 200, "VDRL modificada (USR)"), rightAligned(319, 200, "No reactivo"),
                        text(454, 200, "No reactivo")));

        assertEquals(List.of("GLUCEMIA = 88", "VDRL modificada (USR) = No reactivo"), namesAndValues(pdf));
    }

    // Las cabeceras repetidas se descartan aunque el número de página cambie de cifras, pero una
    // etiqueta "Resultado:" que cae en el mismo lugar en varias páginas se conserva.
    @Test
    void discardsRepeatedHeadersButKeepsRepeatedResultLabels() throws IOException {
        String[] studies = {"FERRITINA", "VDRL", "UREA"};
        String[] values = {"19", "Negativo", "111"};
        List<List<Line>> pages = new java.util.ArrayList<>();
        for (int index = 0; index < studies.length; index++) {
            boolean qualitative = values[index].equals("Negativo");
            pages.add(page(header(index + 9, 11), text(28, 200, studies[index], true),
                    text(28, 220, "Resultado:"), rightAligned(319, 220, values[index]),
                    text(335, 220, qualitative ? "" : "mg/dl"), text(454, 220, "hasta 20")));
        }

        assertEquals(List.of("FERRITINA = 19", "VDRL = Negativo", "UREA = 111"),
                namesAndValues(report(pages.toArray(List[]::new))));
    }

    @Test
    void joinsANameThatContinuesInLowerCaseAndIgnoresObservations() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "Proteínas totales"), rightAligned(319, 200, "7,30"), text(335, 200, "g/dl"),
                text(28, 220, "Actividad lítica funcional de la vía"), rightAligned(319, 220, "71,09"),
                text(335, 220, "U/mL"), text(28, 230, "clásica del complemento (CH 50)"),
                text(28, 250, "Observaciones"), text(260, 250, "Perfil sin particularidades.")));

        assertEquals(List.of("Proteínas totales = 7,30",
                "Actividad lítica funcional de la vía clásica del complemento (CH 50) = 71,09"), namesAndValues(pdf));
    }

    @Test
    void readsATiterAsAValueAndNotAsATime() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "GLUCEMIA"), rightAligned(319, 200, "88"), text(335, 200, "mg/dL"),
                text(454, 200, "70-99"),
                text(28, 220, "ANTICUERPOS ANTINUCLEARES (FAN)"), rightAligned(319, 220, "1:80"),
                text(454, 220, "Menor a 1:40")));

        assertEquals(List.of("GLUCEMIA = 88", "ANTICUERPOS ANTINUCLEARES (FAN) = 1:80"), namesAndValues(pdf));
    }

    // Una denominación con "/" no es una unidad.
    @Test
    void keepsNamesWithASlashThatAreNotUnits() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "Albumina"), rightAligned(319, 200, "4,10"), text(335, 200, "g/dl"),
                text(380, 200, "3,4 - 4,8 g/dl"),
                text(28, 212, "Globulinas"), rightAligned(319, 212, "2,50"), text(335, 212, "g/dl"),
                text(28, 224, "Relación A/G"), rightAligned(319, 224, "1,64")));

        assertEquals(List.of("Albumina = 4,10", "Globulinas = 2,50", "Relación A/G = 1,64"), namesAndValues(pdf));
    }

    // Algunas serologías informan el valor sin denominación, debajo del título y de sus metadatos.
    @Test
    void namesAValueWithoutLabelFromTheTitleAboveItsMetadata() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "UREMIA"), rightAligned(319, 200, "29"), text(335, 200, "mg/dL"), text(454, 200, "13-43"),
                text(28, 230, "Anticuerpos anti-Ag de superficie de hepatitis B", true, 11),
                text(28, 242, "Tipo de muestra: Suero"), text(28, 254, "Método: Quimioluminiscencia"),
                rightAligned(319, 278, "25,4"), text(335, 278, "UI/L"), text(454, 278, "No reactivo: menor a 10")));

        assertEquals(List.of("UREMIA = 29", "Anticuerpos anti-Ag de superficie de hepatitis B = 25,4"),
                namesAndValues(pdf));
    }

    // Sin unidad ni rango, o con un párrafo largo en el medio, no se busca el título.
    @Test
    void doesNotNameAnOrphanValueFromADistantTitle() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "UREMIA"), rightAligned(319, 200, "29"), text(335, 200, "mg/dL"), text(454, 200, "13-43"),
                text(28, 230, "SEROLOGIA", true, 11), text(28, 242, "Tipo de muestra: Suero"),
                rightAligned(319, 266, "12"),
                text(28, 290, "OTRO ESTUDIO", true, 11), text(28, 302, "Nota uno"), text(28, 314, "Nota dos"),
                text(28, 326, "Nota tres"), text(28, 338, "Nota cuatro"),
                rightAligned(319, 362, "7,5"), text(335, 362, "UI/L")));

        assertEquals(List.of("UREMIA = 29"), namesAndValues(pdf));
    }

    // El patrón describe cómo se observó el FAN/ANA; no es un biomarcador (contrato, sección 9.1).
    @Test
    void ignoresTheImmunofluorescencePatternBelowTheResult() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "GLUCEMIA"), rightAligned(319, 200, "88"), text(335, 200, "mg/dL"), text(454, 200, "70-99"),
                text(28, 230, "Anticuerpos antinucleares (FAN)", true, 11),
                text(28, 242, "Método: Inmunofluorescencia indirecta", false, 7),
                text(28, 262, "Resultado / Título"), rightAligned(319, 262, "Negativo"), text(454, 262, "Negativo"),
                text(28, 274, "Patrón"), rightAligned(319, 274, "AC-0")));

        assertEquals(List.of("GLUCEMIA = 88", "Anticuerpos antinucleares (FAN) = Negativo"), namesAndValues(pdf));
    }

    @Test
    void keepsTheUnitGluedToTheValueOrAfterAnOutOfRangeMark() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "Hemoglobina"), rightAligned(345, 200, "11.7 g/dl"), text(450, 200, "12.0-16.0"),
                text(28, 212, "Neutrófilos Cayados"), rightAligned(345, 212, "0%"),
                text(28, 224, "HEMATOCRITO"), rightAligned(345, 224, "35,0"), text(352, 224, "*"),
                text(362, 224, "%"), text(450, 224, "36,0-46,0")));

        assertEquals(List.of("Hemoglobina = 11.7 [g/dl]", "Neutrófilos Cayados = 0 [%]", "HEMATOCRITO = 35,0 [%]"),
                namesValuesAndUnits(pdf));
    }

    // Sin unidad junto al valor, la unidad queda vacía aunque el rango la mencione.
    @Test
    void doesNotTakeTheUnitFromTheRange() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "UREMIA"), rightAligned(319, 200, "29"), text(335, 200, "mg/dL"), text(454, 200, "13-43"),
                text(28, 212, "Índice aterogénico"), rightAligned(319, 212, "3,0"),
                text(454, 212, "hasta 4,5 mg/dL")));

        assertEquals(List.of("UREMIA = 29 [mg/dL]", "Índice aterogénico = 3,0 [null]"), namesValuesAndUnits(pdf));
    }

    // Una línea del rango puede quedar partida en dos celdas por el espacio entre la condición y el valor.
    @Test
    void joinsARangeLineSplitIntoTwoCells() throws IOException {
        byte[] pdf = report(page(
                text(40, 200, "ESTRADIOL"), rightAligned(239, 200, "85"), text(300, 200, "pg/ml"),
                text(360, 200, "Fase folicular:"), text(440, 200, "12-233 pg/ml"),
                text(360, 210, "Fase lútea:"), text(440, 210, "22-341 pg/ml")));

        assertEquals(List.of("ESTRADIOL <Fase folicular: 12-233 pg/ml\nFase lútea: 22-341 pg/ml>"),
                namesAndRanges(pdf));
    }

    // El rango termina en la primera línea que no sigue su columna, aunque más abajo haya texto alineado.
    @Test
    void endsTheRangeAtTheFirstLineOutsideItsColumn() throws IOException {
        byte[] pdf = report(page(
                text(28, 200, "UREMIA"), rightAligned(319, 200, "29"), text(335, 200, "mg/dL"), text(454, 200, "13-43"),
                text(28, 212, "Método: Enzimático-UV"),
                text(454, 224, "Nota al pie alineada por casualidad")));

        assertEquals(List.of("UREMIA <13-43>"), namesAndRanges(pdf));
    }

    // Un rango debajo del resultado puede tener subtítulos entre sus partes; el texto final no es rango.
    @Test
    void keepsTheSubtitlesOfARangeBelowTheResult() throws IOException {
        byte[] pdf = report(page(
                text(22, 200, "TRIGLICERIDOS"), rightAligned(345, 200, "120"), text(362, 200, "mg/dl"),
                text(22, 211, "Método: Enzimático."),
                text(24, 222, "- Sin ayuno: menor de 175"),
                text(24, 233, "- Con ayuno de 8 horas:"),
                text(24, 244, "Deseable: menor de 150 / Límite: 150-199"),
                text(22, 255, "HEPATOGRAMA"),
                text(22, 266, "BILIRRUBINA DIRECTA"), rightAligned(345, 266, "0,20"), text(362, 266, "mg/dl"),
                text(440, 266, "hasta 0,30")));

        assertEquals(List.of("TRIGLICERIDOS <- Sin ayuno: menor de 175\n- Con ayuno de 8 horas:\n"
                + "Deseable: menor de 150 / Límite: 150-199>", "BILIRRUBINA DIRECTA <hasta 0,30>"),
                namesAndRanges(pdf));
    }

    // Una línea en minúscula continúa una oración de una nota, aunque mencione un límite.
    @Test
    void doesNotStartARangeInTheMiddleOfANote() throws IOException {
        byte[] pdf = report(page(
                text(22, 200, "UREA"), rightAligned(345, 200, "31"), text(362, 200, "mg/dl"), text(440, 200, "17-49"),
                text(22, 211, "Filtrado glomerular"), rightAligned(345, 211, "112"), text(362, 211, "ml/min"),
                text(22, 222, "Excluye casos de peso extremo o condiciones"),
                text(24, 233, "extremas de alimentación. En adultos: mayor a 90 ml/min")));

        assertEquals(List.of("UREA <17-49>", "Filtrado glomerular <null>"), namesAndRanges(pdf));
    }

    // Un límite separado de su condición por el espacio entre columnas sigue siendo parte del rango.
    @Test
    void keepsTheLimitThatFollowsTheConditionOfARange() throws IOException {
        byte[] pdf = report(page(
                text(36, 200, "Colesterol LDL"), rightAligned(264, 200, "110"), text(328, 200, "mg/dl"),
                text(386, 200, "Riesgo bajo"), text(439, 200, ": < a 129 mg/dl"),
                text(386, 211, "Riesgo moderado : 130-189 mg/dl")));

        assertEquals(List.of("Colesterol LDL <Riesgo bajo : < a 129 mg/dl\nRiesgo moderado : 130-189 mg/dl>"),
                namesAndRanges(pdf));
    }

    private record Line(float x, float y, String text, boolean bold, float size, boolean alignRight) {}

    private static Line text(float x, float y, String text) {
        return text(x, y, text, false);
    }

    private static Line text(float x, float y, String text, boolean bold) {
        return text(x, y, text, bold, 8);
    }

    private static Line text(float x, float y, String text, boolean bold, float size) {
        return new Line(x, y, text, bold, size, false);
    }

    private static Line rightAligned(float right, float y, String text) {
        return new Line(right, y, text, true, 8, true);
    }

    private static Line[] header(int page, int pages) {
        return new Line[]{text(28, 120, "Paciente : PACIENTE DE PRUEBA"), text(362, 120, "Página " + page + " de " + pages),
                text(28, 132, "Protocolo Nº : 830000000001")};
    }

    private static List<Line> page(Object... items) {
        List<Line> lines = new java.util.ArrayList<>();
        for (Object item : items) {
            if (item instanceof Line line) lines.add(line);
            else lines.addAll(List.of((Line[]) item));
        }
        return lines;
    }

    @SafeVarargs
    private static byte[] report(List<Line>... pages) throws IOException {
        try (PDDocument document = new PDDocument(); ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            PDType1Font regular = new PDType1Font(Standard14Fonts.FontName.HELVETICA);
            PDType1Font bold = new PDType1Font(Standard14Fonts.FontName.HELVETICA_BOLD);
            for (List<Line> lines : pages) {
                PDPage page = new PDPage(PDRectangle.A4);
                document.addPage(page);
                try (PDPageContentStream content = new PDPageContentStream(document, page)) {
                    for (Line line : lines) {
                        if (line.text().isEmpty()) continue;
                        PDType1Font font = line.bold() ? bold : regular;
                        float x = line.alignRight()
                                ? line.x() - font.getStringWidth(line.text()) / 1000 * line.size() : line.x();
                        content.beginText();
                        content.setFont(font, line.size());
                        content.newLineAtOffset(x, PDRectangle.A4.getHeight() - line.y());
                        content.showText(line.text());
                        content.endText();
                    }
                }
            }
            document.save(output);
            return output.toByteArray();
        }
    }

    private static List<String> namesAndValues(byte[] pdf) throws IOException {
        return RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(pdf))).stream()
                .map(row -> row.name() + " = " + row.value()).toList();
    }

    private static List<String> namesValuesAndUnits(byte[] pdf) throws IOException {
        return RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(pdf))).stream()
                .map(row -> row.name() + " = " + row.value() + " [" + row.unit() + "]").toList();
    }

    private static List<String> namesAndRanges(byte[] pdf) throws IOException {
        return RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(pdf))).stream()
                .map(row -> row.name() + " <" + row.range() + ">").toList();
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
