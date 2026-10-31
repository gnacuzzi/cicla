package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Cell;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Kind;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.function.ToDoubleFunction;
import java.util.stream.Collectors;

/**
 * Reconstruye las filas "denominación → valor" de un informe a partir de sus celdas, sin depender
 * del diseño de un laboratorio: la columna de valores se deduce de cómo se alinean los números en
 * cada página. Ante la duda no se emite la fila, porque es preferible que la paciente agregue un
 * resultado en la revisión a que confirme uno mal asociado.
 *
 * <p>Las únicas palabras que se reconocen son términos genéricos de los informes en español
 * ("Resultado", "Valor hallado", "Interpretación", "Patrón", "Orina"), no propios de un laboratorio.
 */
final class RowAssembler {
    /**
     * Denominación, valor, unidad y rango tal como figuran; {@code valueKind} es la forma del valor.
     * {@code unit} y {@code range} son {@code null} si el documento no los informa; un rango en varias
     * líneas las une con "\n" (contrato, sección 3.3).
     */
    record Row(int page, String name, String value, Kind valueKind, String unit, String range) {}

    /** Valor de una fila y la unidad que lo acompaña, si la tiene. */
    private record Measurement(Cell value, Cell unit) {
        String unitText() {
            return unit == null ? null : unit.text();
        }
    }

    /**
     * Etiquetas que no nombran al estudio: la denominación está en el título anterior. También es
     * genérica cualquier etiqueta que empiece con "resultado" ("Resultado / Título").
     */
    private static final Set<String> GENERIC_LABELS = Set.of("valor hallado", "valor");
    /**
     * Filas que no son resultados: la interpretación, el patrón de inmunofluorescencia del FAN/ANA
     * (contrato, sección 9.1) y los comentarios.
     */
    private static final Set<String> IGNORED_LABELS = Set.of("interpretacion", "patron", "observaciones",
            "observacion", "comentarios", "comentario", "nota");
    /** Encabezados de columna que pueden caer en la columna de valores. */
    private static final Set<String> COLUMN_HEADINGS = Set.of("resultado", "resultados", "valor", "valores",
            "unidad", "unidades");
    private static final String URINE = "orina";
    private static final String ABSOLUTE_SUFFIX = ": valor absoluto";

    private static final float EDGE_TOLERANCE = 8;
    private static final float CLUSTER_TOLERANCE = 6;
    private static final int MAX_TEXT_VALUE_LENGTH = 40;
    /** Líneas de metadatos ("Tipo de muestra", "Método") que pueden separar un valor de su título. */
    private static final int MAX_METADATA_LINES = 3;
    /** Separación máxima, en tamaños de fuente, entre dos líneas de un mismo rango. */
    private static final float MAX_RANGE_LINE_GAP = 2;
    private static final double REPEATED_PAGES_RATIO = 0.6;
    private static final double COMPARABLE_COLUMN_RATIO = 0.75;

    private RowAssembler() {}

    static List<Row> assemble(List<Cell> cells) {
        return assemble(cells, new PdfProcessingBudget(PdfProcessingLimits.DEFAULT));
    }

    static List<Row> assemble(List<Cell> cells, PdfProcessingBudget budget) {
        PdfProcessingLimits.requireWithin(cells.size(), budget.limits.maxCells());
        DocumentState document = new DocumentState(budget);
        Map<Integer, List<Cell>> byPage = withoutRepeatedHeaderAndFooter(cells, budget).stream()
                .collect(Collectors.groupingBy(Cell::page, TreeMap::new, Collectors.toList()));
        for (List<Cell> page : byPage.values()) new PageAssembler(page, document).assemble();
        return document.rows;
    }

    // ---------------------------------------------------------------------------------------------
    // Cabecera y pie

    /**
     * En informes de varias páginas, una línea que se repite completa en el mismo lugar de la mayoría
     * de las páginas es cabecera o pie. Se compara la línea entera, no cada celda, porque una etiqueta
     * como "Resultado:" puede caer en la misma posición en varias páginas por casualidad. No se exigen
     * todas las páginas porque algunas (por ejemplo, una de notas) omiten la cabecera.
     */
    private static List<Cell> withoutRepeatedHeaderAndFooter(List<Cell> cells, PdfProcessingBudget budget) {
        Map<Integer, List<Line>> linesByPage = new TreeMap<>();
        cells.stream().collect(Collectors.groupingBy(Cell::page))
                .forEach((page, pageCells) -> linesByPage.put(page, lines(pageCells, budget::inputRow)));
        if (linesByPage.size() < 2) return cells;
        int repeated = Math.max(2, (int) Math.ceil(linesByPage.size() * REPEATED_PAGES_RATIO));
        Map<String, Set<Integer>> pagesByKey = new HashMap<>();
        linesByPage.forEach((page, lines) -> lines.forEach(
                line -> pagesByKey.computeIfAbsent(repetitionKey(line), key -> new HashSet<>()).add(page)));
        // Una línea con unidad o rango es un resultado, nunca cabecera ni pie.
        return linesByPage.values().stream().flatMap(List::stream)
                .filter(line -> pagesByKey.get(repetitionKey(line)).size() < repeated || hasUnitOrRange(line))
                .flatMap(line -> line.cells().stream()).toList();
    }

    private static boolean hasUnitOrRange(Line line) {
        return line.cells().stream().anyMatch(cell -> cell.kind() == Kind.UNIT || cell.kind() == Kind.RANGE);
    }

    // Los números de página cambian entre páginas ("Página 2 de 13", "Página 12 de 13"), por eso cada
    // número se reemplaza por un mismo símbolo.
    private static String repetitionKey(Line line) {
        return line.text().replaceAll("\\d+", "#") + "@" + Math.round(line.cells().getFirst().x() / 4) + ","
                + Math.round(line.baseline() / 3);
    }

    // ---------------------------------------------------------------------------------------------
    // Una página

    private record Line(float baseline, List<Cell> cells) {
        float fontSize() {
            return (float) cells.stream().mapToDouble(Cell::fontSize).max().orElse(0);
        }

        boolean bold() {
            return cells.getFirst().bold();
        }

        String text() {
            return cells.stream().map(Cell::text).collect(Collectors.joining(" "));
        }
    }

    /** Columna de valores de una página: borde (izquierdo o derecho) donde se alinean los números. */
    private record Column(boolean rightAligned, float edge, float left, float right) {
        boolean anchors(Cell cell) {
            float position = rightAligned ? cell.right() : cell.x();
            return Math.abs(position - edge) <= EDGE_TOLERANCE;
        }

        boolean overlaps(Cell cell) {
            return cell.x() <= right && cell.right() >= left;
        }
    }

    /** Recuerda si el texto actual pertenece a un examen de orina, que no se extrae. */
    private static final class UrineSection {
        private Line heading;

        boolean active() {
            return heading != null;
        }

        // La sección la abre el primer título que menciona la orina y solo la cierra otro título igual
        // o más destacado; las líneas de método que vuelven a mencionarla no la reemplazan.
        void update(Line line) {
            if (normalize(line.text()).contains(URINE)) {
                if (heading == null) heading = line;
            } else if (heading != null && line.fontSize() >= heading.fontSize() - 0.1f
                    && (line.bold() || !heading.bold())) {
                heading = null;
            }
        }
    }

    /** Lo que se arrastra de una página a la siguiente. */
    private static final class DocumentState {
        private final List<Row> rows = new ArrayList<>();
        private final UrineSection urine = new UrineSection();
        private Column lastColumn;
        private boolean numericRowSeen;
        private final PdfProcessingBudget budget;

        DocumentState(PdfProcessingBudget budget) { this.budget = budget; }
    }

    private static final class PageAssembler {
        private final List<Line> lines;
        private final Column column;
        private final UrineSection urine;
        private final List<Row> rows;
        private final DocumentState document;
        private final Set<Line> consumed = new HashSet<>();

        // Una página sin números (por ejemplo, solo con un resultado cualitativo) usa la columna de la
        // página anterior.
        PageAssembler(List<Cell> cells, DocumentState document) {
            List<Cell> useful = cells.stream()
                    .filter(cell -> cell.kind() != Kind.FLAG && cell.kind() != Kind.NOISE && cell.kind() != Kind.DATE)
                    .toList();
            Column own = valueColumn(useful);
            this.lines = lines(useful, document.budget::assembledRow);
            this.column = own != null ? own : document.lastColumn;
            if (own != null) document.lastColumn = own;
            this.document = document;
            this.urine = document.urine;
            this.rows = document.rows;
        }

        void assemble() {
            for (int index = 0; index < lines.size(); index++) {
                Line line = lines.get(index);
                if (consumed.contains(line)) continue;
                int valueIndex = column == null ? -1 : valueIndex(line);
                if (valueIndex < 0) {
                    urine.update(line);
                    continue;
                }
                if (line.cells().get(valueIndex).kind() == Kind.NUMBER) document.numericRowSeen = true;
                if (!urine.active()) addRows(index, line, valueIndex);
            }
        }

        private void addRows(int index, Line line, int valueIndex) {
            Cell value = line.cells().get(valueIndex);
            List<Cell> label = line.cells().subList(0, valueIndex);
            if (label.stream().anyMatch(cell -> cell.kind() != Kind.TEXT)) return;
            String name;
            float labelFont;
            if (label.isEmpty()) {
                // Solo un valor numérico puede tomar la denominación de la línea de arriba.
                Line above = value.kind() == Kind.NUMBER ? nameAbove(index) : null;
                if (above == null && value.kind() == Kind.NUMBER && hasUnitOrRangeAfter(line, valueIndex)) {
                    above = titleAbove(index, value.fontSize());
                }
                if (above == null) return;
                name = above.text();
                labelFont = above.fontSize();
                consumed.add(above);
            } else {
                name = joined(label);
                labelFont = label.getFirst().fontSize();
            }
            String normalizedName = normalize(stripColon(name));
            if (IGNORED_LABELS.contains(normalizedName) || normalizedName.contains(URINE)) return;
            if (isGenericLabel(normalizedName)) {
                Line heading = headingAbove(index, labelFont);
                if (heading == null) return;
                name = heading.text();
            } else {
                Line continuation = continuationBelow(index, label.isEmpty() ? null : label.getFirst());
                if (continuation != null) {
                    name = name + " " + continuation.text();
                    consumed.add(continuation);
                }
            }
            String finalName = stripColon(name);
            if (finalName.isEmpty()) return;
            String unit = unitAfter(line.cells(), valueIndex);
            String range = rangeAfter(index, unit == null ? valueIndex : valueIndex + 1, true);
            document.budget.result();
            rows.add(new Row(value.page(), finalName, value.text(), value.kind(), unit, range));
            Measurement absolute = absoluteValue(index, line, valueIndex);
            if (absolute != null) {
                String absoluteRange = rangeAfter(index, line.cells().indexOf(absolute.unit()), false);
                document.budget.result();
                rows.add(new Row(value.page(), finalName + ABSOLUTE_SUFFIX, absolute.value().text(),
                        absolute.value().kind(), absolute.unitText(), absoluteRange));
            }
        }

        /**
         * Rango de referencia de la fila de la línea {@code index}: empieza en la celda de texto o de
         * rango que sigue a la celda {@code after} (el valor o su unidad) y sigue en las líneas de abajo
         * que tienen una celda alineada con ese comienzo, hasta el próximo resultado. Así no se toma la
         * columna de resultados anteriores, que está más a la derecha. Si la línea no tiene rango y
         * {@code searchBelow} lo permite, se busca debajo, en líneas con forma de rango.
         */
        private String rangeAfter(int index, int after, boolean searchBelow) {
            Line line = lines.get(index);
            List<Cell> cells = line.cells();
            if (after + 1 < cells.size() && isRangeText(cells.get(after + 1))) {
                Cell start = cells.get(after + 1);
                List<String> parts = new ArrayList<>(List.of(textFrom(cells, after + 1)));
                float previous = line.baseline();
                for (int next = index + 1; next < lines.size(); next++) {
                    Line below = lines.get(next);
                    if (endsRange(below, previous, start.fontSize())) break;
                    int aligned = alignedWith(below.cells(), start);
                    if (aligned < 0) break;
                    parts.add(textFrom(below.cells(), aligned));
                    previous = below.baseline();
                }
                return String.join("\n", parts);
            }
            return searchBelow ? rangeBelow(index) : null;
        }

        /**
         * Rango informado en líneas propias debajo del resultado, sin columna de referencia. Empieza en
         * la primera línea con forma de rango que no continúa una oración (no empieza en minúscula) e
         * incluye los subtítulos que separan sus partes ("Valores con ayuno de 8 horas:"), pero no el
         * texto que sigue a la última línea de rango.
         */
        private String rangeBelow(int index) {
            Line line = lines.get(index);
            List<String> parts = new ArrayList<>();
            int lastRange = -1;
            float previous = line.baseline();
            for (int next = index + 1; next < lines.size(); next++) {
                Line below = lines.get(next);
                if (endsRange(below, previous, line.fontSize())) break;
                previous = below.baseline();
                boolean rangeLine = below.cells().getFirst().kind() == Kind.RANGE
                        && !Character.isLowerCase(below.text().charAt(0));
                if (rangeLine || !parts.isEmpty()) parts.add(below.text());
                if (rangeLine) lastRange = parts.size();
            }
            return lastRange < 0 ? null : String.join("\n", parts.subList(0, lastRange));
        }

        private boolean endsRange(Line line, float previousBaseline, float fontSize) {
            return line.baseline() - previousBaseline > MAX_RANGE_LINE_GAP * fontSize || valueIndex(line) >= 0;
        }

        /** Primera celda de la línea que cae en la columna de valores, o -1. */
        private int valueIndex(Line line) {
            List<Cell> cells = line.cells();
            for (int index = 0; index < cells.size(); index++) {
                Cell cell = cells.get(index);
                boolean candidate = switch (cell.kind()) {
                    case NUMBER, RANGE -> column.anchors(cell) || (index > 0 && followedByUnitOrRange(cells, index));
                    case TEXT -> isTextValue(cell, index);
                    default -> false;
                };
                if (candidate) return index;
                if (cell.kind() != Kind.TEXT && cell.x() > column.right()) return -1;
            }
            return -1;
        }

        /**
         * Un número fuera de la columna principal es un valor si lo sigue su unidad o su rango, como
         * cuando un laboratorio alinea algunas determinaciones en otra posición. Los números de la
         * cabecera ("Página 1 de 2", el protocolo) no tienen unidad.
         */
        private boolean followedByUnitOrRange(List<Cell> cells, int index) {
            if (index + 1 >= cells.size() || cells.get(index - 1).kind() != Kind.TEXT) return false;
            Kind next = cells.get(index + 1).kind();
            return next == Kind.UNIT || (next == Kind.RANGE && cells.get(index).kind() == Kind.NUMBER);
        }

        // Un valor textual ("Negativo") necesita una denominación a su izquierda y aparece después de
        // la primera fila numérica, para no confundirlo con los encabezados de columna.
        private boolean isTextValue(Cell cell, int index) {
            // Un texto que empieza con un número y no se reconoció como valor con unidad ("2 U.T.") es dudoso.
            return index > 0 && document.numericRowSeen && column.overlaps(cell)
                    && !Character.isDigit(cell.text().charAt(0))
                    && cell.text().length() <= MAX_TEXT_VALUE_LENGTH && !cell.text().endsWith(":")
                    && !COLUMN_HEADINGS.contains(normalize(cell.text()));
        }

        /** Línea inmediatamente superior, sin valores, que contiene la denominación de una fila. */
        private Line nameAbove(int index) {
            if (index == 0) return null;
            Line row = lines.get(index);
            Line above = lines.get(index - 1);
            if (consumed.contains(above) || valueIndex(above) >= 0) return null;
            if (above.cells().stream().anyMatch(cell -> cell.kind() != Kind.TEXT)) return null;
            return row.baseline() - above.baseline() <= 1.3f * above.fontSize() ? above : null;
        }

        /**
         * Título en negrita de un estudio que informa su valor sin denominación, separado de él por
         * líneas de metadatos en letra más chica ("Tipo de muestra", "Método"), como en algunas serologías.
         */
        private Line titleAbove(int index, float valueFont) {
            for (int previous = index - 1; previous >= 0 && previous >= index - 1 - MAX_METADATA_LINES; previous--) {
                Line line = lines.get(previous);
                if (consumed.contains(line) || valueIndex(line) >= 0) return null;
                if (line.bold()) return line;
                if (line.fontSize() > valueFont) return null;
            }
            return null;
        }

        private static boolean hasUnitOrRangeAfter(Line line, int valueIndex) {
            if (valueIndex + 1 >= line.cells().size()) return false;
            Kind next = line.cells().get(valueIndex + 1).kind();
            return next == Kind.UNIT || next == Kind.RANGE;
        }

        /** Título más cercano por encima, destacado al menos como la etiqueta genérica. */
        private Line headingAbove(int index, float labelFont) {
            for (int previous = index - 1; previous >= 0 && previous >= index - 6; previous--) {
                Line line = lines.get(previous);
                if (valueIndex(line) >= 0) return null;
                if (line.bold() || line.fontSize() >= labelFont) return line;
            }
            return null;
        }

        /**
         * Línea inferior que continúa la denominación: muy cercana y con el mismo estilo, en mayúsculas
         * como el nombre o siguiendo la frase en minúscula, o entre paréntesis como "(RDW)".
         */
        private Line continuationBelow(int index, Cell label) {
            if (index + 1 >= lines.size()) return null;
            Line row = lines.get(index);
            Line below = lines.get(index + 1);
            if (consumed.contains(below) || valueIndex(below) >= 0 || below.cells().size() != 1) return null;
            Cell text = below.cells().getFirst();
            if (text.kind() != Kind.TEXT) return null;
            float distance = below.baseline() - row.baseline();
            if (text.text().startsWith("(")) return distance <= 2 * text.fontSize() ? below : null;
            if (label == null || distance > 1.3f * label.fontSize()) return null;
            boolean sameStyle = label.bold() == text.bold() && Math.abs(label.fontSize() - text.fontSize()) <= 0.5f
                    && text.x() >= label.x() - 2 && text.x() <= label.x() + 12;
            boolean continues = (isUpperCase(label.text()) && isUpperCase(text.text()))
                    || Character.isLowerCase(text.text().charAt(0));
            return sameStyle && continues ? below : null;
        }

        /**
         * Segundo valor de la fila con su propia unidad (fórmula absoluta). Un número sin unidad a la
         * derecha, como una columna de resultados anteriores, no cuenta. El valor puede estar en una
         * línea contigua cuando el laboratorio lo corta.
         */
        private Measurement absoluteValue(int index, Line line, int valueIndex) {
            List<Cell> cells = line.cells();
            int range = -1;
            for (int i = valueIndex + 1; i < cells.size() && range < 0; i++) {
                if (cells.get(i).kind() == Kind.RANGE) range = i;
            }
            if (range < 0) return null;
            for (int i = range + 1; i < cells.size(); i++) {
                Cell cell = cells.get(i);
                if (cell.kind() == Kind.NUMBER) {
                    boolean withUnit = i + 1 < cells.size() && cells.get(i + 1).kind() == Kind.UNIT;
                    return withUnit ? new Measurement(cell, cells.get(i + 1)) : null;
                }
                if (cell.kind() == Kind.UNIT) {
                    Cell value = valueNextTo(index, cells.get(range).right(), cell);
                    return value == null ? null : new Measurement(value, cell);
                }
            }
            return null;
        }

        /** Número en una línea contigua, entre el rango anterior y la unidad que lo acompaña. */
        private Cell valueNextTo(int index, float after, Cell unit) {
            for (int neighbour : new int[]{index + 1, index - 1}) {
                if (neighbour < 0 || neighbour >= lines.size()) continue;
                Line line = lines.get(neighbour);
                if (Math.abs(line.baseline() - lines.get(index).baseline()) > 1.3f * unit.fontSize()) continue;
                for (Cell cell : line.cells()) {
                    if (cell.kind() == Kind.NUMBER && cell.x() >= after && cell.right() <= unit.x() + 1) {
                        consumed.add(line);
                        return cell;
                    }
                }
            }
            return null;
        }
    }

    // ---------------------------------------------------------------------------------------------
    // Líneas y columnas

    /** Agrupa celdas cuyas líneas base están a menos de media altura de fuente. */
    private static List<Line> lines(List<Cell> cells, Runnable beforeRow) {
        List<Cell> sorted = cells.stream().sorted(Comparator.comparingDouble(Cell::baseline)).toList();
        List<Line> lines = new ArrayList<>();
        List<Cell> current = new ArrayList<>();
        float start = 0;
        float font = 0;
        for (Cell cell : sorted) {
            if (!current.isEmpty() && cell.baseline() - start > 0.5f * Math.max(font, cell.fontSize())) {
                beforeRow.run();
                lines.add(line(current));
                current = new ArrayList<>();
            }
            if (current.isEmpty()) {
                start = cell.baseline();
                font = 0;
            }
            current.add(cell);
            font = Math.max(font, cell.fontSize());
        }
        if (!current.isEmpty()) {
            beforeRow.run();
            lines.add(line(current));
        }
        return lines;
    }

    private static Line line(List<Cell> cells) {
        List<Cell> ordered = cells.stream().sorted(Comparator.comparingDouble(Cell::x)).toList();
        float baseline = (float) cells.stream().mapToDouble(Cell::baseline).max().orElse(0);
        return new Line(baseline, ordered);
    }

    /**
     * Columna donde se alinean más valores numéricos, por el borde derecho o por el izquierdo según
     * el laboratorio. Si otra columna tiene una cantidad parecida (por ejemplo, resultados anteriores)
     * se prefiere la de más a la izquierda, que es la que sigue a la denominación.
     */
    private static Column valueColumn(List<Cell> cells) {
        List<Cell> numbers = cells.stream().filter(cell -> cell.kind() == Kind.NUMBER).toList();
        if (numbers.isEmpty()) return null;
        List<List<Cell>> byRight = clusters(numbers, Cell::right);
        List<List<Cell>> byLeft = clusters(numbers, Cell::x);
        int bestRight = byRight.stream().mapToInt(List::size).max().orElse(0);
        int bestLeft = byLeft.stream().mapToInt(List::size).max().orElse(0);
        List<Cell> right = leftmostLarge(byRight, bestRight);
        List<Cell> left = leftmostLarge(byLeft, bestLeft);
        boolean rightAligned = bestRight > bestLeft || (bestRight == bestLeft && minX(right) < minX(left));
        List<Cell> members = rightAligned ? right : left;
        double edge = members.stream().mapToDouble(rightAligned ? Cell::right : Cell::x).average().orElse(0);
        return new Column(rightAligned, (float) edge, minX(members),
                (float) members.stream().mapToDouble(Cell::right).max().orElse(0));
    }

    private static List<List<Cell>> clusters(List<Cell> cells, ToDoubleFunction<Cell> edge) {
        List<Cell> sorted = cells.stream().sorted(Comparator.comparingDouble(edge)).toList();
        List<List<Cell>> clusters = new ArrayList<>();
        List<Cell> current = new ArrayList<>();
        for (Cell cell : sorted) {
            if (!current.isEmpty() && edge.applyAsDouble(cell) - edge.applyAsDouble(current.getLast()) > CLUSTER_TOLERANCE) {
                clusters.add(current);
                current = new ArrayList<>();
            }
            current.add(cell);
        }
        if (!current.isEmpty()) clusters.add(current);
        return clusters;
    }

    // Una columna alternativa necesita casi tantos números como la mejor, para que un número suelto
    // (como el de página) no desplace a la columna de valores.
    private static List<Cell> leftmostLarge(List<List<Cell>> clusters, int best) {
        return clusters.stream().filter(cluster -> cluster.size() >= best * COMPARABLE_COLUMN_RATIO)
                .min(Comparator.comparingDouble(RowAssembler::minX)).orElse(List.of());
    }

    private static float minX(List<Cell> cells) {
        return (float) cells.stream().mapToDouble(Cell::x).min().orElse(Float.MAX_VALUE);
    }

    // ---------------------------------------------------------------------------------------------
    // Texto

    private static boolean isRangeText(Cell cell) {
        return cell.kind() == Kind.RANGE || cell.kind() == Kind.TEXT;
    }

    /**
     * Texto desde la celda {@code start} y las de rango o texto que la siguen en la línea: un rango
     * puede quedar partido en dos celdas ("Fase lútea:" y "22-341 pg/ml"). Se detiene antes de un
     * número o una unidad, que pertenecen a otra columna.
     */
    private static String textFrom(List<Cell> cells, int start) {
        List<String> parts = new ArrayList<>(List.of(cells.get(start).text()));
        for (int i = start + 1; i < cells.size() && isRangeText(cells.get(i)); i++) parts.add(cells.get(i).text());
        return String.join(" ", parts);
    }

    /** Índice de la celda alineada a la izquierda con {@code start}, o -1. */
    private static int alignedWith(List<Cell> cells, Cell start) {
        for (int i = 0; i < cells.size(); i++) {
            if (Math.abs(cells.get(i).x() - start.x()) <= EDGE_TOLERANCE) return i;
        }
        return -1;
    }

    /** Unidad informada inmediatamente después del valor, en la misma línea. */
    private static String unitAfter(List<Cell> cells, int valueIndex) {
        if (valueIndex + 1 >= cells.size()) return null;
        Cell next = cells.get(valueIndex + 1);
        return next.kind() == Kind.UNIT ? next.text() : null;
    }

    private static boolean isGenericLabel(String normalizedName) {
        return GENERIC_LABELS.contains(normalizedName) || normalizedName.startsWith("resultado");
    }

    private static String joined(List<Cell> cells) {
        return cells.stream().map(Cell::text).collect(Collectors.joining(" "));
    }

    /** Quita el ":" final que algunos laboratorios agregan a la denominación (contrato, sección 9.1). */
    private static String stripColon(String name) {
        return name.strip().replaceAll("\\s*:$", "").strip();
    }

    private static boolean isUpperCase(String text) {
        return text.chars().anyMatch(Character::isLetter) && text.equals(text.toUpperCase(Locale.ROOT));
    }

    /** Minúsculas y sin tildes, para comparar con términos genéricos. */
    static String normalize(String text) {
        String decomposed = Normalizer.normalize(stripColon(text), Normalizer.Form.NFD);
        return decomposed.replaceAll("\\p{M}", "").toLowerCase(Locale.ROOT);
    }
}
