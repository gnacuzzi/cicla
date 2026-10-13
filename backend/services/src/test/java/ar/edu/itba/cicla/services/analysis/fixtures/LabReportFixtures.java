package ar.edu.itba.cicla.services.analysis.fixtures;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.time.LocalDate;
import java.util.List;
import java.util.Objects;

/**
 * Informes sintéticos guardados en {@code src/test/resources/analysis/lab-reports} junto con lo que
 * el extractor debería obtener de cada uno. Todos los datos son inventados.
 */
public final class LabReportFixtures {
    private static final String DIRECTORY = "/analysis/lab-reports/";

    /** Fecha de ingreso de ambos informes; no confundir con la fecha de nacimiento de la cabecera. */
    private static final LocalDate ADMISSION_DATE = LocalDate.of(2026, 3, 15);

    public static final LabReportFixture THYROID_PANEL = new LabReportFixture("panel-tiroideo.pdf", 1,
            ADMISSION_DATE, List.of(
                    result("GLUCEMIA", "91", "mg/dl", "70-99", "Glucemia en ayuno", "alterada: 100-125", "Embarazadas: 70-92", "Según ADA 2016"),
                    result("AC-ANTI PEROXIDASA ULTRASENSIBLE- ATPO", "< 15,0", "UI/ml", "hasta 34,0"),
                    result("T4L-TIROXINA LIBRE", "1,18", "ng/dl", "de 0,93 a 1,70", "Valores embarazadas:", "1er. trimestre: 0,90 - 1,50", "2do trimestre: 0,80 - 1,30", "3er. trimestre: 0,70 - 1,20"),
                    result("TSH - Tirotrofina", "2,41", "µUI/mL", "0,27-4,20")),
            List.of());

    // Por decisión de extracción se descartan la interpretación textual de la
    // serología y el examen de orina, cuyas filas comparten nombre con biomarcadores de sangre.
    public static final LabReportFixture COMPLETE_CHECKUP = new LabReportFixture("chequeo-completo.pdf", 5,
            ADMISSION_DATE, List.of(
                    result("Recuento de Glóbulos Rojos(1)", "4,62", "10e12/L", "3,93-5,22"),
                    result("Hemoglobina (2)", "13,1", "g/dl", "11,2-15,7"),
                    result("Hematocrito (3)", "39", "%", "34-45"),
                    result("VCM (4)", "86,2", "fL", "79,4-94,8"),
                    result("HCM (4)", "28,4", "pg", "25,6-32,2"),
                    result("CHCM (4)", "33,0", "g/dL", "32,2-35,5"),
                    result("RDW % (4)", "13,1", "%", "11,7-14,4"),
                    result("Recuento de Glóbulos Blancos", "7,8", "10e9/L", "4,0-10,0"),
                    result("Neutrofilos en cayado", "0", "%"),
                    result("Neutrofilos en cayado: valor absoluto", "0,0", "10e9/L"),
                    result("Neutrófilos Segmentados", "58", "%", "34-71"),
                    result("Neutrofilos segmentados: valor absoluto", "4,5", "10e9/L", "1,6-6,1"),
                    result("Linfocitos", "29", "%", "19-52"),
                    result("Linfocitos: valor absoluto", "2,3", "10e9/L", "1,2-3,7"),
                    result("Monocitos", "7", "%", "5-13"),
                    result("Monocitos: valor absoluto", "0,5", "10e9/L", "0,2-0,9"),
                    result("Basófilos", "0", "%", "0-1"),
                    result("Basofilos: valor absoluto", "0,0", "10e9/L", "0,0-0,1"),
                    result("Eosinofilos", "6", "%", "1-6"),
                    result("Eosinofilos: valor absoluto", "0,5", "10e9/L", "0,0-0,4"),
                    result("Recuento de Plaquetas", "241", "10e9/L", "182-369"),
                    result("GLUCEMIA", "88", "mg/dL", "Según ADA 2024", "Glucemia en ayuno: 70 - 99", "Alterada: 100 - 125", "Embarazadas: 70 - 92"),
                    result("UREMIA", "29", "mg/dL", "13-43"),
                    result("Creatininemia", "0,81", "mg/dL", "0,51-0,95"),
                    result("IFGe", "Mayor de 90", "mL/min/1,73 m2", "Mayor o igual a 90 (según", "Guías KDIGO 2024).", "Entre 60 y 89, si no hay otros", "marcadores de", "Enfermedad renal, no se", "considera Enfermedad renal", "crónica.", "Menor de 60: disminuido"),
                    result("URICEMIA", "4,10", "mg/dL", "2,40-5,70"),
                    result("COLESTEROL TOTAL", "176", "mg/dL", "Valor deseable: menor a 200", "Valor límite: de 200 a 239", "Valor elevado: mayor a 240"),
                    result("HDL Colesterol", "58", "mg/dL", "Hombres: mayor a 40", "Mujeres: mayor a 50", "Según NCEP-ATPIII"),
                    result("Índice de Castelli (Col.Total/Col.HDL)", "3,0", null, "hasta 4,5"),
                    result("NO-HDL Colesterol", "118", "mg/dL", "Óptimo: menor a 130", "Riesgo alto: mayor a 190"),
                    result("COLESTEROL LDL", "104", "mg/dL", "Valor óptimo: menor de 100", "Valor cercano al óptimo: 100 -", "129", "Valores límite: entre 130-159", "Valor elevado: entre 160 - 189", "Valor muy elevado: mayor a 190"),
                    result("TRIGLICERIDEMIA", "70", "mg/dL", "Sin ayuno de 12 hs: menor a 175", "Valor deseable: menor a 150", "Valor límite: de 150 a 199", "Val. elevado: entre 200 y 499", "Val. muy elevado:mayor a 500"),
                    result("Proteínas totales", "7,30", "g/dL", "6,40-8,30"),
                    result("Albúmina", "4,40", "g/dL", "3,50-5,20"),
                    result("Bilirrubina total", "0,72", "mg/dL", "hasta 1,20"),
                    result("Bilirrubina directa", "0,21", "mg/dL", "hasta 0,30"),
                    result("Bilirrubina Indirecta", "0,51", "mg/dL", "hasta 0,85"),
                    result("GPT (ALAT)", "19", "U/L", "hasta 33"),
                    result("GOT (ASAT)", "21", "U/L", "hasta 32"),
                    result("FAL (Fosfatasa Alcalina)", "72", "U/L", "35-105"),
                    result("TSH - Tirotrofina", "1,96", "µUI/mL", "0,27-4,20"),
                    result("VITAMINA D 25 (OH)", "34,5", "ng/ml", "Deficiencia: menor a 20", "Insuficiencia: 21-29", "Suficiencia: 30-100", "Toxicidad: mayor a 100"),
                    result("Antígeno de SUPERFICIE de HEPATITIS B (HBsAg)", "0,41", "COI", "No reactivo: menor a 0,90", "Indeterminado: 0,90 a 0,99", "Reactivo: mayor o igual a 1"),
                    result("VDRL modificada (USR)", "No reactivo", null, "No reactivo")),
            List.of("Interpretación:", "Aspecto", "Color", "pH", "Densidad", "Proteínas", "Nitritos",
                    "Hemoglobina", "Urobilinógeno", "Glucosa", "Bilirrubina", "Cetonas", "Células Epiteliales",
                    "Leucocitos", "Hematíes", "Mucus"));

    private LabReportFixtures() {}

    public static List<LabReportFixture> all() {
        return List.of(THYROID_PANEL, COMPLETE_CHECKUP);
    }

    private static ExpectedResult result(String originalName, String value, String unit, String... referenceLines) {
        return new ExpectedResult(originalName, value, unit, List.of(referenceLines));
    }

    /**
     * @param discardedNames denominaciones que figuran en el documento pero que el extractor no debe
     *                       devolver como resultado.
     */
    public record LabReportFixture(String fileName, int pages, LocalDate analysisDate,
                                   List<ExpectedResult> expectedResults, List<String> discardedNames) {
        public LabReportFixture {
            expectedResults = List.copyOf(expectedResults);
            discardedNames = List.copyOf(discardedNames);
        }

        public byte[] content() {
            try (InputStream input = Objects.requireNonNull(
                    LabReportFixtures.class.getResourceAsStream(DIRECTORY + fileName), fileName)) {
                return input.readAllBytes();
            } catch (IOException exception) {
                throw new UncheckedIOException(exception);
            }
        }
    }

    /** Resultado esperado en el orden del documento; {@code null} indica que el dato no figura. */
    public record ExpectedResult(String originalName, String value, String unit, List<String> referenceLines) {
        public ExpectedResult {
            referenceLines = List.copyOf(referenceLines);
        }
    }
}
