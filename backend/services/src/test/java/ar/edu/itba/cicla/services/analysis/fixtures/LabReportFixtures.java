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

    /**
     * Fecha del análisis en todos los informes (ingreso, toma de muestra o fecha de la orden, según el
     * laboratorio). No confundir con la fecha de nacimiento ni con la de impresión de la cabecera.
     */
    private static final LocalDate ANALYSIS_DATE = LocalDate.of(2026, 3, 15);

    public static final LabReportFixture THYROID_PANEL = new LabReportFixture("panel-tiroideo.pdf", 1, true,
            ANALYSIS_DATE, List.of(
                    result("GLUCEMIA", "91", "mg/dl", "70-99", "Glucemia en ayuno", "alterada: 100-125", "Embarazadas: 70-92", "Según ADA 2016"),
                    result("AC-ANTI PEROXIDASA ULTRASENSIBLE- ATPO", "< 15,0", "UI/ml", "hasta 34,0"),
                    result("T4L-TIROXINA LIBRE", "1,18", "ng/dl", "de 0,93 a 1,70", "Valores embarazadas:", "1er. trimestre: 0,90 - 1,50", "2do trimestre: 0,80 - 1,30", "3er. trimestre: 0,70 - 1,20"),
                    result("TSH - Tirotrofina", "2,41", "µUI/mL", "0,27-4,20")),
            List.of());

    // Por decisión de extracción se descartan la interpretación textual de la
    // serología y el examen de orina, cuyas filas comparten nombre con biomarcadores de sangre.
    public static final LabReportFixture COMPLETE_CHECKUP = new LabReportFixture("chequeo-completo.pdf", 5, true,
            ANALYSIS_DATE, List.of(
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

    // Otro laboratorio: tipografía monoespaciada, nombres en mayúsculas con sangría, marcas ↑ ↓ que no
    // forman parte del valor y rangos de la glucosa en líneas debajo del resultado.
    public static final LabReportFixture UPPERCASE_WITH_FLAGS = new LabReportFixture(
            "informe-mayusculas-con-marcas.pdf", 2, false, ANALYSIS_DATE, List.of(
                    result("RECUENTO DE GLOBULOS ROJOS", "4,52", "millones/mm3", "3,80-5,10"),
                    result("HEMATOCRITO", "35,0", "%", "36,0-46,0"),
                    result("HEMOGLOBINA", "11,6", "g/dl", "12,0-16,0"),
                    result("VOLUMEN CORPUSCULAR MEDIO", "84,0", "fl", "80,0-100,0"),
                    result("RDW", "15,2", "%", "11,5-14,5"),
                    result("RECUENTO DE GLOBULOS BLANCOS", "6,10", "mil/mm3", "4,00-10,00"),
                    result("NEUTROFILOS", "55,0", "%", "40,0-70,0"),
                    result("LINFOCITOS", "35,1", "%", "20,0-45,0"),
                    result("NEUTROFILOS ABSOLUTOS", "3,36", "mil/mm3", "1,80-7,00"),
                    result("GLUCOSA EN SANGRE", "91", "mg/dl", "-Valor de referencia con ayuno de 8 hs: 70-100",
                            "-Sin ayuno: mayor o igual que 200"),
                    result("UREA EN SANGRE", "31", "mg/dl", "17-49"),
                    result("CREATININA EN SANGRE", "0,70", "mg/dl", "0,50-0,90"),
                    result("ESTIMACION DE FILTRADO GLOMERULAR", "112", "ml/min", "mayor a 90"),
                    result("COLESTEROL TOTAL", "212", "mg/dl", "menor a 200"),
                    result("COLESTEROL HDL", "48", "mg/dl", "mayor a 40"),
                    result("TRIGLICERIDOS", "120", "mg/dl", "menor a 150")),
            List.of("ASPECTO", "PROTEINAS", "GLUCOSA"));

    // Otro laboratorio: columna de resultados anteriores que no se extrae, separador de miles,
    // "VALOR HALLADO" que toma el nombre del título, una fila de FUM que no es un resultado y un código
    // de barras impreso como texto.
    public static final LabReportFixture PREVIOUS_RESULT_COLUMN = new LabReportFixture(
            "informe-con-resultado-anterior.pdf", 2, false, ANALYSIS_DATE, List.of(
                    result("RECUENTO DE GLOBULOS ROJOS", "4.510.000", "/mm3", "4000000 - 5500000 /mm3"),
                    result("HEMATOCRITO", "38,8", "%", "35,0 - 48,0 %"),
                    result("DOSAJE DE HEMOGLOBINA", "12,9", "g/dl", "11,0 - 15,0 g/dl"),
                    result("VOLUMEN CORPUSCULAR MEDIO", "86,0", "fL", "75,0 - 94,0 fL"),
                    result("HEMOGLOBINA CORPUSCULAR MEDIA", "28,6", "pg"),
                    result("CARACTERISTICAS DE LA SERIE ROJA", "Se observan elementos normales.", null),
                    result("RECUENTO DE GLOBULOS BLANCOS", "7.300", "/mm3", "4200 - 11000 /mm3"),
                    result("NEUTRÓFILOS SEGMENTADOS", "58", "%"),
                    result("LINFOCITOS", "33", "%"),
                    result("RECUENTO DE PLAQUETAS", "265.000", "/mm3", "165000 - 396000 /mm3"),
                    result("GLUCEMIA", "94", "mg/dl", "70 -110 mg/dl"),
                    result("TSH", "2,35", "mUI/L", "0,55 - 4,78 mUI/L"),
                    result("ESTRADIOL", "85", "pg/ml", "Fase folicular: 12-233 pg/ml",
                            "Pico ovulatorio: 41-398 pg/ml", "Fase lútea: 22-341 pg/ml")),
            List.of("VALOR HALLADO", "FECHA DE ULTIMA MENSTRUACION (FUM)"));

    // Otro laboratorio: nombres con ":" final que se quita, fórmula relativa y absoluta en la misma
    // fila (la absoluta se denomina "<nombre>: valor absoluto"), nombres cortados en dos líneas y
    // valores absolutos una línea por debajo del resto de su fila.
    public static final LabReportFixture RELATIVE_AND_ABSOLUTE_FORMULA = new LabReportFixture(
            "informe-formula-relativa-y-absoluta.pdf", 2, false, ANALYSIS_DATE, List.of(
                    result("Glóbulos rojos", "4.380.000", "/mm3.", "4.000.000 a 5.200.000 /mm3."),
                    result("Hematocrito", "40,1", "%", "36,0 a 46,0 %"),
                    result("Hemoglobina", "13,2", "g/dl", "12,0 a 16,0 g/dl"),
                    result("Volumen Corpuscular Medio (VCM)", "91,5", "fl", "80,0 a 100,0 fl"),
                    result("Hb. Corpuscular Media (HCM)", "30,1", "pg.", "26,0 a 34,0 pg."),
                    result("Indice de Distribución Eritrocitaria (RDW)", "12,9", "%", "11,5 a 14,5 %"),
                    result("Serie roja", "Normal", null),
                    result("Glóbulos blancos", "7.100", "/mm3.", "4.500 a 10.500 /mm3."),
                    result("Neutrófilos en cayado", "1,0", "%", "0,0 a 2,0 %"),
                    result("Neutrófilos en cayado: valor absoluto", "71", "/mm3.", "0 a 200 /mm3."),
                    result("Neutrófilos segmentados", "60,2", "%", "42,0 a 72,0 %"),
                    result("Neutrófilos segmentados: valor absoluto", "4.274", "/mm3.", "1.800 a 7.700 /mm3."),
                    result("Eosinófilos", "2,1", "%", "0,2 a 5,0 %"),
                    result("Eosinófilos: valor absoluto", "149", "/mm3.", "100 a 700 /mm3."),
                    result("Linfocitos", "30,5", "%", "25,0 a 45,0 %"),
                    result("Linfocitos: valor absoluto", "2.166", "/mm3.", "1.500 a 4.800 /mm3."),
                    result("Monocitos", "6,2", "%", "0,4 a 10,0 %"),
                    result("Monocitos: valor absoluto", "440", "/mm3.", "180 a 700 /mm3."),
                    result("Serie blanca", "Normal", null),
                    result("Recuento de Plaquetas", "290.000", "/mm3.", "150.000 a 450.000 /mm3."),
                    result("Eritrosedimentación", "9", "mm", "Hasta 15 mm"),
                    result("Glucemia", "89", "mg/dl", "70 a 110 mg/dl"),
                    result("Colesterol total", "182", "mg/dl", "Hasta 200 mg/dl")),
            List.of("Serie roja: recuento e índices hematimétricos",
                    "Serie blanca: recuento y formula leucocitaria relativa y absoluta",
                    "Fórmula Relativa", "Fórmula Absoluta"));

    private LabReportFixtures() {}

    public static List<LabReportFixture> all() {
        return List.of(THYROID_PANEL, COMPLETE_CHECKUP, UPPERCASE_WITH_FLAGS, PREVIOUS_RESULT_COLUMN,
                RELATIVE_AND_ABSOLUTE_FORMULA);
    }

    private static ExpectedResult result(String originalName, String value, String unit, String... referenceLines) {
        return new ExpectedResult(originalName, value, unit, List.of(referenceLines));
    }

    /**
     * @param ownerPasswordProtected si el PDF se abre sin contraseña pero no permite modificarlo, como
     *                               los informes del primer laboratorio.
     * @param discardedNames denominaciones que figuran en el documento pero que el extractor no debe
     *                       devolver como resultado.
     */
    public record LabReportFixture(String fileName, int pages, boolean ownerPasswordProtected,
                                   LocalDate analysisDate, List<ExpectedResult> expectedResults,
                                   List<String> discardedNames) {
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

    /**
     * Resultado esperado en el orden del documento; {@code null} indica que el dato no figura.
     * {@code referenceLines} son las líneas del rango de referencia, en el orden del documento.
     */
    public record ExpectedResult(String originalName, String value, String unit, List<String> referenceLines) {
        public ExpectedResult {
            referenceLines = List.copyOf(referenceLines);
        }
    }
}
