package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.text.Normalizer;
import java.util.List;
import java.util.Locale;
import java.util.Optional;
import java.util.regex.Pattern;
import org.springframework.stereotype.Component;

@Component
public class BiomarkerMatcher {
    private static final Pattern TRAILING_NOTE = Pattern.compile("\\s*\\(\\s*\\d+\\s*\\)\\s*:?[\\s]*$");
    private static final Pattern DIACRITICS = Pattern.compile("\\p{M}+");
    private static final Pattern NON_ALPHANUMERIC = Pattern.compile("[^\\p{L}\\p{N}]+");
    private static final Pattern WHITESPACE = Pattern.compile("\\s+");

    private final BiomarkerCatalogDao catalog;

    public BiomarkerMatcher(BiomarkerCatalogDao catalog) {
        this.catalog = catalog;
    }

    /**
     * Devuelve una equivalencia solo cuando nombre y unidad identifican un único biomarcador.
     * Una respuesta vacía no distingue todavía entre ausencia, incompatibilidad o ambigüedad;
     * esos estados forman parte de SCRUM-51.
     */
    Optional<BiomarkerMatch> match(String originalName, String originalUnit) {
        if (!hasText(originalName)) return Optional.empty();

        List<BiomarkerMatch> matches = catalog.findActiveByNormalizedAlias(normalizeName(originalName)).stream()
                .map(candidate -> matchUnit(candidate, originalUnit))
                .flatMap(Optional::stream)
                .toList();
        return matches.size() == 1 ? Optional.of(matches.getFirst()) : Optional.empty();
    }

    static String normalizeName(String originalName) {
        if (originalName == null) return null;
        String withoutNote = TRAILING_NOTE.matcher(Normalizer.normalize(originalName, Normalizer.Form.NFKC))
                .replaceFirst("");
        String uppercase = withoutNote.toUpperCase(Locale.ROOT);
        String withoutDiacritics = DIACRITICS.matcher(Normalizer.normalize(uppercase, Normalizer.Form.NFD))
                .replaceAll("");
        return NON_ALPHANUMERIC.matcher(withoutDiacritics).replaceAll(" ").strip();
    }

    private static Optional<BiomarkerMatch> matchUnit(BiomarkerDefinition biomarker, String originalUnit) {
        if (biomarker.units().isEmpty()) {
            return hasText(originalUnit) ? Optional.empty()
                    : Optional.of(new BiomarkerMatch(biomarker, null, null));
        }
        if (!hasText(originalUnit)) return Optional.empty();

        String unitLookupKey = normalizeUnitForLookup(originalUnit);
        List<BiomarkerUnit> units = biomarker.units().stream()
                .filter(unit -> normalizeUnitForLookup(unit.alias()).equals(unitLookupKey))
                .toList();
        if (units.isEmpty()) return Optional.empty();
        BiomarkerUnit unit = units.getFirst();
        boolean sameCanonicalUnit = units.stream().allMatch(candidate ->
                candidate.normalizedUnit().equals(unit.normalizedUnit())
                        && candidate.unitKey().equals(unit.unitKey()));
        if (!sameCanonicalUnit) return Optional.empty();
        return Optional.of(new BiomarkerMatch(biomarker, unit.normalizedUnit(), unit.unitKey()));
    }

    private static String normalizeUnitForLookup(String unit) {
        return WHITESPACE.matcher(Normalizer.normalize(unit, Normalizer.Form.NFKC).strip()).replaceAll("");
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }
}
