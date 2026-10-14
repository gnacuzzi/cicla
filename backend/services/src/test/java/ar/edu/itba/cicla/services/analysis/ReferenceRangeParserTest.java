package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

class ReferenceRangeParserTest {
    @ParameterizedTest(name = "\"{0}\" va de {1} a {2}")
    @CsvSource(delimiter = '|', nullValues = "null", value = {
            // Intervalos simples, con o sin unidad.
            "70-99|70|99", "0,27-4,20|0,27|4,20", "70 -110 mg/dl|70|110", "de 0,93 a 1,70|0,93|1,70",
            "4.000.000 a 5.200.000 /mm3.|4.000.000|5.200.000", "0,0 a 2,0 %|0,0|2,0", "11,0 - 15,0 g/dl|11,0|15,0",
            // Límites únicos: el comparador queda en el texto original.
            "hasta 34,0|null|34,0", "Hasta 15 mm|null|15", "menor a 200|null|200", "< 5|null|5",
            "mayor a 90|90|null", "Mayor o igual a 90|90|null",
            // Condicionados o textuales: sin límites.
            "Hombres: mayor a 40|null|null", "Valor deseable: menor a 200|null|null", "No reactivo|null|null",
            "Fase folicular: 12-233 pg/ml|null|null", "Entre 60 y 89, si no hay otros|null|null"})
    void decomposesOnlySimpleIntervalsAndSingleBounds(String text, String minimum, String maximum) {
        assertEquals(new ReferenceRange(minimum, maximum, text), ReferenceRangeParser.parse(text));
    }

    // Varias líneas son varios rangos según una condición (contrato, sección 3.3).
    @Test
    void keepsRangesInSeveralLinesWithoutLimits() {
        String text = "70-99\nGlucemia en ayuno\nalterada: 100-125";

        assertEquals(new ReferenceRange(null, null, text), ReferenceRangeParser.parse(text));
    }

    @Test
    void returnsNoRangeWhenTheDocumentReportsNone() {
        assertNull(ReferenceRangeParser.parse(null));
    }
}
