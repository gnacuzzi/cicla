package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.services.analysis.PositionedTextReader.Fragment;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Clasifica los fragmentos de un informe según la forma de su texto, sin depender del diseño de un
 * laboratorio en particular. La forma no alcanza para decidir el rol: "Negativo" puede ser un valor
 * o una denominación y "mayor a 90" un valor o un rango. Ese rol se decide después, según la columna.
 */
final class FragmentClassifier {
    enum Kind { NUMBER, UNIT, RANGE, FLAG, DATE, NOISE, TEXT }

    /** Parte de un fragmento con su forma. Un fragmento con valor y unidad da dos celdas. */
    record Cell(int page, Kind kind, String text, float x, float right, float baseline, float fontSize,
                boolean bold) {}

    private static final String NUMBER = "(?:\\d{1,3}(?:\\.\\d{3})+(?:,\\d+)?|\\d+(?:[.,]\\d+)?)";
    private static final Pattern NUMBER_VALUE = Pattern.compile("[<>≤≥]?\\s*" + NUMBER);
    private static final Pattern NUMBER_AND_REST = Pattern.compile("([<>≤≥]?\\s*" + NUMBER + ")\\s*(.+)");
    private static final Pattern INTERVAL = Pattern.compile(NUMBER + "\\s*(?:-|–|\\ba\\b|\\by\\b)\\s*" + NUMBER);
    private static final Pattern BOUND = Pattern.compile(
            "(?:\\bhasta|\\b(?:menor|mayor)(?:\\s+o\\s+igual)?\\s+(?:a|de|que)|[<>≤≥])\\s*" + NUMBER,
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);
    private static final Pattern DATE = Pattern.compile("\\d{1,2}/\\d{1,2}(?:/\\d{2,4})?|\\d{1,2}:\\d{2}(?::\\d{2})?");
    private static final Pattern FLAG = Pattern.compile("[↑↓*]+");
    private static final Pattern FLAGS_INSIDE = Pattern.compile("\\s*[↑↓]+\\s*");
    private static final Pattern LONG_DIGITS = Pattern.compile("\\d{10,}");
    private static final Pattern MULTIPLIER = Pattern.compile("(?:x\\s*)?10(?:\\^|e)\\d+.*", Pattern.CASE_INSENSITIVE);

    /** Unidades habituales que no tienen "/" ni "%". */
    private static final Set<String> PLAIN_UNITS = Set.of("fl", "fl.", "pg", "pg.", "mm", "coi", "ui", "u",
            "seg", "seg.", "mm3", "ml", "g", "mg", "ng", "kg", "cel", "células");
    private static final int MAX_UNIT_LENGTH = 20;

    private FragmentClassifier() {}

    static List<Cell> classify(List<Fragment> fragments) {
        List<Cell> cells = new ArrayList<>();
        for (Fragment fragment : fragments) cells.addAll(classify(fragment));
        return cells;
    }

    static List<Cell> classify(Fragment fragment) {
        String text = fragment.text().strip();
        Kind kind = kindOf(text);
        if (kind != Kind.TEXT) return List.of(cell(fragment, kind, text, fragment.x(), fragment.right()));
        return splitValueAndUnit(fragment, text);
    }

    static Kind kindOf(String text) {
        String trimmed = text.strip();
        if (trimmed.isEmpty()) return Kind.NOISE;
        if (LONG_DIGITS.matcher(trimmed).matches()) return Kind.NOISE;
        if (FLAG.matcher(trimmed).matches()) return Kind.FLAG;
        if (DATE.matcher(trimmed).matches()) return Kind.DATE;
        if (NUMBER_VALUE.matcher(trimmed).matches()) return Kind.NUMBER;
        if (isRange(trimmed)) return Kind.RANGE;
        if (isUnit(trimmed)) return Kind.UNIT;
        return Kind.TEXT;
    }

    private static boolean isRange(String text) {
        return INTERVAL.matcher(text).find() || BOUND.matcher(text).find();
    }

    private static boolean isUnit(String text) {
        if (text.length() > MAX_UNIT_LENGTH) return false;
        if (text.equals("%") || PLAIN_UNITS.contains(text.toLowerCase(Locale.ROOT))) return true;
        if (MULTIPLIER.matcher(text).matches()) return true;
        // Un texto que empieza con un número es un valor, tal vez seguido de su unidad ("0%", "5 /uL").
        if (Character.isDigit(text.charAt(0)) || "<>≤≥".indexOf(text.charAt(0)) >= 0) return false;
        // Con "/" se aceptan espacios ("mL /min/ 1,73 m2"); sin "/" no, para no tomar "RDW % (4)".
        if (text.contains("/")) return !text.matches(".*\\p{L}{9,}.*");
        return text.matches("\\S*%\\S*");
    }

    /** Separa un valor seguido de su unidad en el mismo fragmento ("4.59 x 10^6/ul", "0%", "60,2 %"). */
    private static List<Cell> splitValueAndUnit(Fragment fragment, String text) {
        Matcher matcher = NUMBER_AND_REST.matcher(FLAGS_INSIDE.matcher(text).replaceAll(" ").strip());
        if (matcher.matches() && isUnit(matcher.group(2).strip())) {
            String value = matcher.group(1).strip();
            String unit = matcher.group(2).strip();
            // Sin la posición de cada carácter, el corte se estima en proporción a la longitud del texto.
            float width = fragment.right() - fragment.x();
            float valueRight = fragment.x() + width * value.length() / text.length();
            float unitX = fragment.right() - width * unit.length() / text.length();
            return List.of(cell(fragment, Kind.NUMBER, value, fragment.x(), valueRight),
                    cell(fragment, Kind.UNIT, unit, unitX, fragment.right()));
        }
        return List.of(cell(fragment, Kind.TEXT, text, fragment.x(), fragment.right()));
    }

    private static Cell cell(Fragment fragment, Kind kind, String text, float x, float right) {
        return new Cell(fragment.page(), kind, text, x, right, fragment.baseline(), fragment.fontSize(),
                fragment.bold());
    }
}
