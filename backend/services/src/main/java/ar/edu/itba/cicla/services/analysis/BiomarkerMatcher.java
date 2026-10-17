package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.text.Normalizer;
import java.util.List;
import java.util.Locale;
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

    BiomarkerAssociation match(String originalName, String originalUnit) {
        if (!hasText(originalName)) {
            return BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH);
        }

        String normalizedName = normalizeName(originalName);
        List<BiomarkerDefinition> candidates = catalog.findActiveByNormalizedAlias(normalizedName);
        if (candidates.isEmpty()) return unmatchedName(normalizedName);

        List<BiomarkerDefinition> compatible = candidates.stream()
                .filter(candidate -> hasCompatibleUnit(candidate, originalUnit))
                .toList();
        if (compatible.isEmpty()) {
            return BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_UNIT);
        }
        if (compatible.size() > 1) {
            return BiomarkerAssociation.ambiguous(AssociationReason.MULTIPLE_CATALOG_MATCHES,
                    compatible.stream().map(BiomarkerDefinition::code).sorted().toList());
        }

        BiomarkerDefinition matched = compatible.getFirst();
        AssociationReason reason = matched.units().isEmpty()
                ? AssociationReason.ALIAS_WITHOUT_UNIT
                : exactAliasAndUnit(matched, originalName, originalUnit)
                        ? AssociationReason.EXACT_ALIAS_AND_UNIT
                        : AssociationReason.NORMALIZED_ALIAS_AND_UNIT;
        return BiomarkerAssociation.matched(reason, matched.code());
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

    private BiomarkerAssociation unmatchedName(String normalizedName) {
        var configuredAmbiguity = catalog.findAmbiguousAssociationByNormalizedAlias(normalizedName);
        if (configuredAmbiguity.isPresent()) return configuredAmbiguity.orElseThrow();

        for (String marker : catalog.findIncompatibleContextMarkers()) {
            String withoutContext = removePhrase(normalizedName, marker);
            if (withoutContext != null && hasText(withoutContext)
                    && !catalog.findActiveByNormalizedAlias(withoutContext).isEmpty()) {
                return BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_CONTEXT);
            }
        }
        return BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH);
    }

    private static String removePhrase(String normalizedName, String normalizedPhrase) {
        if (!hasText(normalizedPhrase)) return null;
        String paddedName = " " + normalizedName + " ";
        String paddedPhrase = " " + normalizedPhrase.strip() + " ";
        if (!paddedName.contains(paddedPhrase)) return null;
        return WHITESPACE.matcher(paddedName.replace(paddedPhrase, " ")).replaceAll(" ").strip();
    }

    private static boolean hasCompatibleUnit(BiomarkerDefinition biomarker, String originalUnit) {
        if (biomarker.units().isEmpty()) {
            return !hasText(originalUnit);
        }
        if (!hasText(originalUnit)) return false;

        String unitLookupKey = normalizeUnitForLookup(originalUnit);
        List<BiomarkerUnit> units = biomarker.units().stream()
                .filter(unit -> normalizeUnitForLookup(unit.alias()).equals(unitLookupKey))
                .toList();
        if (units.isEmpty()) return false;
        BiomarkerUnit unit = units.getFirst();
        return units.stream().allMatch(candidate ->
                candidate.normalizedUnit().equals(unit.normalizedUnit())
                        && candidate.unitKey().equals(unit.unitKey()));
    }

    private static boolean exactAliasAndUnit(BiomarkerDefinition biomarker, String originalName,
                                             String originalUnit) {
        String name = originalName.strip();
        String unit = originalUnit.strip();
        return biomarker.aliases().stream().anyMatch(name::equals)
                && biomarker.units().stream().anyMatch(candidate -> candidate.alias().equals(unit));
    }

    private static String normalizeUnitForLookup(String unit) {
        return WHITESPACE.matcher(Normalizer.normalize(unit, Normalizer.Form.NFKC).strip()).replaceAll("");
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }
}
