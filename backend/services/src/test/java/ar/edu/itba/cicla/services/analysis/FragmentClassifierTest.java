package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Cell;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Kind;
import ar.edu.itba.cicla.services.analysis.PositionedTextReader.Fragment;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.ExpectedResult;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.LabReportFixture;
import java.io.IOException;
import java.util.List;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class FragmentClassifierTest {
    @ParameterizedTest(name = "\"{0}\" es {1}")
    @CsvSource(delimiter = '|', value = {
            // Valores numéricos de distintos laboratorios.
            "4,52|NUMBER", "4.510.000|NUMBER", "4.59|NUMBER", "< 15,0|NUMBER", "0,0|NUMBER", "1.003|NUMBER",
            // Títulos de una dilución: ocupan la columna de valores como un número.
            "1:80|NUMBER", "1:160|NUMBER", "1 : 40|NUMBER", "1/320|NUMBER",
            // Unidades.
            "mg/dl|UNIT", "%|UNIT", "10e12/L|UNIT", "x 10^6/ul|UNIT", "/mm3.|UNIT", "µUI/mL|UNIT",
            "mL/min/1,73 m2|UNIT", "mL /min/ 1,73 m2|UNIT", "millones/mm3|UNIT", "fl|UNIT", "pg.|UNIT",
            "COI|UNIT", "mm|UNIT",
            // Rangos de referencia en sus distintas formas.
            "70-99|RANGE", "0,27-4,20|RANGE", "4000000 - 5500000 /mm3|RANGE", "70 -110 mg/dl|RANGE",
            "0,0 a 2,0 %|RANGE", "de 0,93 a 1,70|RANGE", "hasta 34,0|RANGE", "Hasta 15 mm|RANGE",
            "menor a 200|RANGE", "Mayor o igual a 90 (según|RANGE", "Fase folicular: 12-233 pg/ml|RANGE",
            "-Valor de referencia con ayuno de 8 hs: 70-100|RANGE",
            // Marcas, fechas y ruido.
            "↑|FLAG", "↓|FLAG", "15/03/2026|DATE", "10/01/26|DATE", "02/3|DATE", "08:30|DATE", "15/03/2026 09:12|DATE", "01:30|DATE", "1/12|DATE", "20/06/2024 07:27 h|DATE",
            "1111111011101110011000001101001111111|NOISE",
            // Texto: denominaciones, títulos, notas y valores cualitativos.
            "GLUCEMIA|TEXT", "Hemoglobina (2)|TEXT", "RDW % (4)|TEXT", "Glóbulos rojos:|TEXT",
            "Índice de Castelli (Col.Total/Col.HDL)|TEXT", "Relación A/G|TEXT", "Negativo|TEXT", "No reactivo|TEXT",
            "Se observan elementos normales.|TEXT",
            // Una unidad no tiene ":" ni comparadores.
            ": < a 129 mg/dl|TEXT", "Según ADA 2016|TEXT", "Fecha: 15/03/26 08:30|TEXT",
            "IFGe no es aplicable para pacientes menores de 18 años, embarazadas|TEXT"})
    void classifiesByShape(String text, Kind kind) {
        assertEquals(kind, FragmentClassifier.kindOf(text));
    }

    @ParameterizedTest(name = "\"{0}\" es un límite: {1}")
    @CsvSource(delimiter = '|', value = {
            "< 15,0|true", "<5|true", ">200|true", "≤ 0,5|true", "Mayor de 90|true", "menor a 0,5|true",
            "mayor o igual a 90|true", "hasta 10|true",
            "92|false", "4,7|false", "2 - 4|false", "Negativo|false", "Mayor o igual a 90 (según|false"})
    void recognizesValuesBoundedByAComparator(String text, boolean bound) {
        assertEquals(bound, FragmentClassifier.isBound(text));
    }

    @ParameterizedTest(name = "\"{0}\" es un título: {1}")
    @CsvSource(delimiter = '|', value = {
            "1:80|true", "1/320|true", "1 : 1280|true", "01:30|false", "1/12|false", "2:80|false", "1:05|false",
            "Positivo 1:80|false"})
    void recognizesTiters(String text, boolean titer) {
        assertEquals(titer, FragmentClassifier.isTiter(text));
    }

    @ParameterizedTest(name = "\"{0}\" se separa en \"{1}\" y \"{2}\"")
    @CsvSource(delimiter = '|', value = {
            "4.59 x 10^6/ul|4.59|x 10^6/ul", "0%|0|%", "60,2 %|60,2|%", "16 mm|16|mm", "5 /uL|5|/uL",
            "35,3 ↓ %|35,3|%", "11.7 g/dl|11.7|g/dl"})
    void splitsValueFollowedByItsUnit(String text, String value, String unit) {
        List<Cell> cells = FragmentClassifier.classify(new Fragment(1, text, 300, 360, 200, 8, false));

        assertEquals(2, cells.size());
        assertEquals(Kind.NUMBER, cells.get(0).kind());
        assertEquals(value, cells.get(0).text());
        assertEquals(Kind.UNIT, cells.get(1).kind());
        assertEquals(unit, cells.get(1).text());
        assertTrue(cells.get(0).right() <= cells.get(1).x(), "el valor queda a la izquierda de la unidad");
    }

    // El espacio chico entre columnas puede pegar la unidad del valor al rango siguiente.
    @Test
    void splitsAUnitGluedToTheStartOfARange() {
        List<Cell> cells = FragmentClassifier.classify(new Fragment(1, "% 0 a 2 %", 242, 299, 200, 8, false));

        assertEquals(List.of(Kind.UNIT, Kind.RANGE), cells.stream().map(Cell::kind).toList());
        assertEquals(List.of("%", "0 a 2 %"), cells.stream().map(Cell::text).toList());
        assertTrue(cells.get(0).right() <= cells.get(1).x(), "la unidad queda a la izquierda del rango");
    }

    @Test
    void doesNotSplitNamesThatStartWithANumber() {
        List<Cell> cells = FragmentClassifier.classify(new Fragment(1, "17-OH progesterona", 30, 120, 200, 8, false));

        assertEquals(List.of(Kind.TEXT), cells.stream().map(Cell::kind).toList());
    }

    static Stream<LabReportFixture> reports() {
        return LabReportFixtures.all().stream();
    }

    // Cada valor numérico y cada unidad esperados tienen que reconocerse con su forma en el informe.
    @ParameterizedTest
    @MethodSource("reports")
    void recognizesExpectedValuesAndUnitsInEveryLayout(LabReportFixture report) throws IOException {
        List<Cell> cells = FragmentClassifier.classify(PositionedTextReader.read(report.content()));

        for (ExpectedResult expected : report.expectedResults()) {
            if (FragmentClassifier.kindOf(expected.value()) == Kind.NUMBER) {
                assertTrue(has(cells, Kind.NUMBER, expected.value()),
                        () -> "No se reconoció el valor de " + expected.originalName() + ": " + expected.value());
            }
            if (expected.unit() != null) {
                assertTrue(has(cells, Kind.UNIT, expected.unit()),
                        () -> "No se reconoció la unidad de " + expected.originalName() + ": " + expected.unit());
            }
        }
    }

    @Test
    void recognizesFlagsDatesAndNoiseThatAreNotResults() throws IOException {
        List<Cell> flags = FragmentClassifier.classify(PositionedTextReader.read(
                LabReportFixtures.UPPERCASE_WITH_FLAGS.content()));
        List<Cell> previous = FragmentClassifier.classify(PositionedTextReader.read(
                LabReportFixtures.PREVIOUS_RESULT_COLUMN.content()));

        assertTrue(has(flags, Kind.FLAG, "↓") && has(flags, Kind.FLAG, "↑"));
        assertTrue(has(previous, Kind.DATE, "02/3"), "la fecha de última menstruación no es un valor");
        assertTrue(has(previous, Kind.DATE, "10/01/26"), "la fecha del resultado anterior no es un valor");
        assertTrue(previous.stream().anyMatch(cell -> cell.kind() == Kind.NOISE), "el código de barras es ruido");
    }

    private static boolean has(List<Cell> cells, Kind kind, String text) {
        return cells.stream().anyMatch(cell -> cell.kind() == kind && cell.text().equals(text));
    }
}
