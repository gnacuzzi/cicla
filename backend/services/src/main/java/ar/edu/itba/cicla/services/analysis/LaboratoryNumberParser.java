package ar.edu.itba.cicla.services.analysis;

import java.math.BigDecimal;
import java.util.Optional;

/** Interpreta números de laboratorio sin perder su precisión decimal. */
final class LaboratoryNumberParser {
    private LaboratoryNumberParser() {}

    static Optional<BigDecimal> parse(String text) {
        if (text == null || text.isBlank()) return Optional.empty();

        String normalized = text.strip().replace(" ", "");
        if (FragmentClassifier.kindOf(normalized) != FragmentClassifier.Kind.NUMBER
                || FragmentClassifier.isBound(normalized) || FragmentClassifier.isTiter(normalized)) {
            return Optional.empty();
        }
        if (normalized.contains(",")) {
            normalized = normalized.replace(".", "").replace(',', '.');
        } else if (normalized.chars().filter(character -> character == '.').count() > 1) {
            normalized = normalized.replace(".", "");
        }

        try {
            return Optional.of(new BigDecimal(normalized));
        } catch (NumberFormatException exception) {
            return Optional.empty();
        }
    }
}
