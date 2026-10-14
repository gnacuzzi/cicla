package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.services.analysis.AnalysisDateFinder.FoundDate;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Cell;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures.LabReportFixture;
import java.io.IOException;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

class AnalysisDateFinderTest {
    private static final LocalDate TODAY = LocalDate.of(2026, 10, 14);
    private static final LocalDate DATE = LocalDate.of(2026, 3, 15);

    /** Los informes que solo dicen "Fecha:" tienen una fecha elegida por descarte, que hay que revisar. */
    private static final Map<String, Boolean> NEEDS_REVIEW = Map.of(
            "panel-tiroideo.pdf", false, "chequeo-completo.pdf", false, "informe-mayusculas-con-marcas.pdf", false,
            "informe-con-resultado-anterior.pdf", true, "informe-formula-relativa-y-absoluta.pdf", true);

    static Stream<LabReportFixture> reports() {
        return LabReportFixtures.all().stream();
    }

    // Cada informe tiene además fecha de nacimiento, de impresión o generación, de última menstruación
    // o de resultados anteriores, que no son la del análisis.
    @ParameterizedTest
    @MethodSource("reports")
    void findsTheDateOfTheSampleInEveryLayout(LabReportFixture report) throws IOException {
        FoundDate found = AnalysisDateFinder.find(
                FragmentClassifier.classify(PositionedTextReader.read(report.content())), TODAY);

        assertEquals(new FoundDate(report.analysisDate(), NEEDS_REVIEW.get(report.fileName())), found,
                report.fileName());
    }

    @Test
    void ignoresBirthPrintingValidationAndMenstruationDates() {
        assertNull(find(line("Fecha de nacimiento:", "01/01/1990"), line("Fecha Impresión: 16/03/2026"),
                line("Validado:", "16/03/2026"), line("FUM:", "02/03/2026"),
                line("A partir del 06/02/2025 se modifica")));
    }

    @Test
    void ignoresDatesWithoutYearWithoutLabelOrThatDoNotExist() {
        assertNull(find(line("FECHA DE ULTIMA MENSTRUACION (FUM)", "02/3"), line("HEMOGRAMA", "10/01/26"),
                line("10/01/26"), line("Ingreso:", "31/02/2026")));
    }

    @Test
    void asksToReviewWhenThereAreSeveralSampleDates() {
        assertEquals(new FoundDate(DATE, true),
                find(line("Ingreso:", "15/03/2026"), line("Muestra recibida: 16/03/2026 08:48:24")));
    }

    // La fecha de la cabecera aparece en todas las páginas; una del cuerpo suele ser de una sola
    // determinación, aunque su etiqueta sea más precisa. Como no coinciden, hay que revisarla.
    @Test
    void prefersTheDateRepeatedInEveryHeader() {
        assertEquals(new FoundDate(DATE, true), find(line(1, "Fecha: 15/03/2026"), line(2, "Fecha: 15/03/2026"),
                line(2, "Muestra recibida: 18/03/2026 08:48:24")));
    }

    // Las cabeceras repiten la misma fecha en cada página: sigue siendo una sola candidata.
    @Test
    void aDateRepeatedInEveryHeaderIsASingleCandidate() {
        assertEquals(new FoundDate(DATE, false),
                find(line(1, "Toma de muestra: 15/03/2026"), line(2, "Toma de muestra: 15/03/2026")));
    }

    @Test
    void completesTwoDigitYearsAndIgnoresFutureDates() {
        assertEquals(new FoundDate(DATE, false), find(line("Fecha de extracción:", "15/03/26 08:30"),
                line("Ingreso:", "20/12/2026")));
    }

    // La etiqueta es el último campo antes de la fecha, no todo el texto de la celda.
    @Test
    void readsOnlyTheFieldRightBeforeTheDate() {
        assertEquals(new FoundDate(DATE, true), find(line("Tipo de muestra: Suero. Fecha: 15/03/2026")));
        assertEquals(new FoundDate(DATE, false), find(line("Documento: 0000 - Fecha de extracción: 15/03/2026")));
    }

    @SafeVarargs
    private static FoundDate find(List<Cell> first, List<Cell>... others) {
        List<Cell> cells = new ArrayList<>(first);
        for (List<Cell> line : others) cells.addAll(line);
        return AnalysisDateFinder.find(cells, TODAY);
    }

    private int nextBaseline = 100;

    private List<Cell> line(String... texts) {
        return line(1, texts);
    }

    private List<Cell> line(int page, String... texts) {
        int baseline = nextBaseline += 12;
        List<Cell> cells = new ArrayList<>();
        float x = 28;
        for (String text : texts) {
            cells.add(new Cell(page, FragmentClassifier.kindOf(text), text, x, x + 100, baseline, 8, false));
            x += 110;
        }
        return cells;
    }
}
