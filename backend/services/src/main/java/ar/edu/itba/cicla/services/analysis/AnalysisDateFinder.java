package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Cell;
import java.time.DateTimeException;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Busca la fecha del análisis, que es la de toma o ingreso de la muestra (contrato, sección 9.2).
 * Cada fecha se reconoce por su etiqueta, el texto que la precede en su celda o en la celda anterior
 * de la misma línea, con términos genéricos de los informes en español. Se descartan la fecha de
 * nacimiento, las de impresión o validación y la de última menstruación, y se ignoran las fechas sin
 * etiqueta, como las de una columna de resultados anteriores.
 *
 * <p>Entre fechas distintas gana la que aparece en más páginas, porque la fecha del análisis está en la
 * cabecera y una fecha del cuerpo suele ser la de una determinación en particular; a igualdad, la de
 * etiqueta preferida y después la primera del documento. Si hay más de una fecha candidata distinta, o
 * la elegida solo tiene una etiqueta genérica ("Fecha:"), hay que revisarla.
 */
final class AnalysisDateFinder {
    /** Fecha elegida; {@code needsReview} indica que había varias candidatas o se eligió por descarte. */
    record FoundDate(LocalDate date, boolean needsReview) {}

    private enum Label { PREFERRED, GENERIC, OTHER }

    /** Una fecha candidata: en qué páginas aparece y si alguna vez tuvo una etiqueta preferida. */
    private static final class Candidate {
        private final Set<Integer> pages = new HashSet<>();
        private boolean preferred;
    }

    /** Solo fechas con año: "02/3" (la FUM de algunos informes) o "1/2" no identifican un análisis. */
    private static final Pattern DATE = Pattern.compile("(?<!\\d)(\\d{1,2})/(\\d{1,2})/(\\d{4}|\\d{2})(?!\\d)");
    private static final Pattern EXCLUDED = Pattern.compile(
            "\\bnac|impresi|emisi|generaci|validaci|validad|informe|entrega|\\bfum\\b|menstruaci|a partir");
    private static final Pattern PREFERRED = Pattern.compile("ingreso|muestra|extracci|recepci|recibid|orden");
    /** "Fecha" o "F." al final de la etiqueta, sin otra palabra que diga de qué es la fecha. */
    private static final Pattern GENERIC = Pattern.compile("(?:.*\\W)?f(?:echa|\\.)");

    private AnalysisDateFinder() {}

    /** @return la fecha del análisis, o {@code null} si el documento no tiene una fecha reconocible. */
    static FoundDate find(List<Cell> cells, LocalDate today) {
        Map<LocalDate, Candidate> candidates = new LinkedHashMap<>();
        for (List<Cell> line : lines(cells)) {
            for (int index = 0; index < line.size(); index++) {
                String text = line.get(index).text();
                Matcher matcher = DATE.matcher(text);
                while (matcher.find()) {
                    LocalDate date = date(matcher, today);
                    if (date == null) continue;
                    String label = labelBefore(text.substring(0, matcher.start()));
                    if (label.isEmpty() && index > 0) label = labelBefore(line.get(index - 1).text());
                    Label kind = labelOf(label);
                    if (kind == Label.OTHER) continue;
                    Candidate candidate = candidates.computeIfAbsent(date, ignored -> new Candidate());
                    candidate.pages.add(line.get(index).page());
                    candidate.preferred |= kind == Label.PREFERRED;
                }
            }
        }
        // El orden del mapa es el del documento, así que a igualdad gana la primera.
        Map.Entry<LocalDate, Candidate> chosen = null;
        for (Map.Entry<LocalDate, Candidate> entry : candidates.entrySet()) {
            if (chosen == null || ranksAbove(entry.getValue(), chosen.getValue())) chosen = entry;
        }
        if (chosen == null) return null;
        return new FoundDate(chosen.getKey(), candidates.size() > 1 || !chosen.getValue().preferred);
    }

    private static boolean ranksAbove(Candidate candidate, Candidate current) {
        if (candidate.pages.size() != current.pages.size()) return candidate.pages.size() > current.pages.size();
        return candidate.preferred && !current.preferred;
    }

    private static Label labelOf(String label) {
        String normalized = RowAssembler.normalize(label);
        if (normalized.isEmpty() || EXCLUDED.matcher(normalized).find()) return Label.OTHER;
        if (PREFERRED.matcher(normalized).find()) return Label.PREFERRED;
        return GENERIC.matcher(normalized).matches() ? Label.GENERIC : Label.OTHER;
    }

    /**
     * Último campo del texto que precede a una fecha: en "Documento: 123 Fecha:" la etiqueta es
     * "123 Fecha", no "Documento". Los campos se separan con ":" o con " - ".
     */
    private static String labelBefore(String text) {
        String before = text.strip().replaceAll("[\\s:]+$", "");
        int dash = before.lastIndexOf(" - ");
        int start = Math.max(before.lastIndexOf(':') + 1, dash < 0 ? 0 : dash + 3);
        return before.substring(start).strip();
    }

    /** Fecha día/mes/año real y no posterior a hoy; un año de dos cifras se completa con el siglo. */
    private static LocalDate date(Matcher matcher, LocalDate today) {
        int year = Integer.parseInt(matcher.group(3));
        if (matcher.group(3).length() == 2) {
            year += 2000;
            if (year > today.getYear()) year -= 100;
        }
        try {
            LocalDate date = LocalDate.of(year, Integer.parseInt(matcher.group(2)), Integer.parseInt(matcher.group(1)));
            return date.isAfter(today) ? null : date;
        } catch (DateTimeException exception) {
            return null;
        }
    }

    /** Celdas agrupadas por línea, de izquierda a derecha. */
    private static List<List<Cell>> lines(List<Cell> cells) {
        List<Cell> sorted = cells.stream()
                .sorted(Comparator.comparingInt(Cell::page).thenComparing(Cell::baseline).thenComparing(Cell::x))
                .toList();
        List<List<Cell>> lines = new ArrayList<>();
        List<Cell> current = new ArrayList<>();
        for (Cell cell : sorted) {
            if (!current.isEmpty()) {
                Cell first = current.getFirst();
                boolean sameLine = first.page() == cell.page()
                        && Math.abs(first.baseline() - cell.baseline()) <= first.fontSize() / 2;
                if (!sameLine) {
                    lines.add(sortedByX(current));
                    current = new ArrayList<>();
                }
            }
            current.add(cell);
        }
        if (!current.isEmpty()) lines.add(sortedByX(current));
        return lines;
    }

    private static List<Cell> sortedByX(List<Cell> line) {
        return line.stream().sorted(Comparator.comparing(Cell::x)).toList();
    }
}
