package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Kind;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Descompone el texto de un rango de referencia según el contrato (sección 3.3). Solo se completan
 * los límites de un intervalo simple ("70-99", "de 0,93 a 1,70") o de un límite único ("hasta 34,0",
 * "mayor a 90"), opcionalmente seguidos de su unidad. Un rango en varias líneas, con una condición
 * ("Hombres: mayor a 40") o textual ("No reactivo") conserva solo su texto original.
 */
final class ReferenceRangeParser {
    private static final String NUMBER = "(\\d+(?:[.,]\\d+)*)";
    private static final Pattern INTERVAL = Pattern.compile(
            "(?:(?:de|entre)\\s+)?" + NUMBER + "\\s*(?:-|–|a|al|y)\\s*" + NUMBER + "(.*)",
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);
    private static final Pattern UPPER_BOUND = Pattern.compile(
            "(hasta|menor(?:\\s+o\\s+igual)?\\s+(?:a|de|que)|<|≤)\\s*" + NUMBER + "(.*)",
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);
    private static final Pattern LOWER_BOUND = Pattern.compile(
            "(desde|mayor(?:\\s+o\\s+igual)?\\s+(?:a|de|que)|>|≥)\\s*" + NUMBER + "(.*)",
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);

    private ReferenceRangeParser() {}

    /** @return el rango, o {@code null} si el documento no informa ninguno. */
    static ReferenceRange parse(String originalText) {
        if (originalText == null || originalText.isBlank()) return null;
        String text = originalText.strip();
        if (!text.contains("\n")) {
            Matcher interval = INTERVAL.matcher(text);
            if (interval.matches() && isUnitOrEmpty(interval.group(3))) {
                return new ReferenceRange(interval.group(1), interval.group(2), originalText);
            }
            Matcher upper = UPPER_BOUND.matcher(text);
            if (upper.matches() && isUnitOrEmpty(upper.group(3))) {
                return new ReferenceRange(null, upper.group(2), originalText, null,
                        isInclusiveComparator(upper.group(1)));
            }
            Matcher lower = LOWER_BOUND.matcher(text);
            if (lower.matches() && isUnitOrEmpty(lower.group(3))) {
                return new ReferenceRange(lower.group(2), null, originalText,
                        isInclusiveComparator(lower.group(1)), null);
            }
        }
        return new ReferenceRange(null, null, originalText);
    }

    private static boolean isUnitOrEmpty(String rest) {
        String unit = rest.strip();
        return unit.isEmpty() || FragmentClassifier.kindOf(unit) == Kind.UNIT;
    }

    private static boolean isInclusiveComparator(String comparator) {
        String normalized = comparator.strip().toLowerCase(java.util.Locale.ROOT);
        return normalized.equals("hasta") || normalized.equals("desde")
                || normalized.equals("≤") || normalized.equals("≥")
                || normalized.contains("o igual");
    }
}
