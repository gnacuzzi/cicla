package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.text.Normalizer;
import java.util.List;
import java.util.Optional;
import java.util.regex.Pattern;

/** Resuelve una unidad original contra las unidades admitidas por un biomarcador. */
final class BiomarkerUnitResolver {
    private static final Pattern WHITESPACE = Pattern.compile("\\s+");

    private BiomarkerUnitResolver() {}

    static Optional<BiomarkerUnit> resolve(BiomarkerDefinition biomarker, String originalUnit) {
        if (!hasText(originalUnit)) return Optional.empty();

        String lookupKey = normalizeForLookup(originalUnit);
        List<BiomarkerUnit> matches = biomarker.units().stream()
                .filter(unit -> normalizeForLookup(unit.alias()).equals(lookupKey))
                .toList();
        if (matches.isEmpty()) return Optional.empty();

        BiomarkerUnit resolved = matches.getFirst();
        boolean consistent = matches.stream().allMatch(candidate ->
                candidate.normalizedUnit().equals(resolved.normalizedUnit())
                        && candidate.unitKey().equals(resolved.unitKey()));
        return consistent ? Optional.of(resolved) : Optional.empty();
    }

    static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    private static String normalizeForLookup(String unit) {
        return WHITESPACE.matcher(Normalizer.normalize(unit, Normalizer.Form.NFKC).strip()).replaceAll("");
    }
}
