package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class BiomarkerMatcherTest {
    @Test
    void normalizesNamesWithoutChangingClinicallySignificantWords() {
        assertEquals("TSH TIROTROFINA", BiomarkerMatcher.normalizeName("  TSH - Tirotrofina: "));
        assertEquals("HEMOGLOBINA", BiomarkerMatcher.normalizeName("Hemoglobina (2)"));
        assertEquals("ACIDO FOLICO", BiomarkerMatcher.normalizeName("Ácido fólico"));
        assertEquals("T4 LIBRE", BiomarkerMatcher.normalizeName("T4 libre"));
    }

    @Test
    void explainsAnExactAliasAndUnitMatch() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        when(catalog.findActiveByNormalizedAlias("GLUCOSA")).thenReturn(List.of(glucose()));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog).match("Glucosa", "mg/dL");

        assertEquals(BiomarkerAssociation.matched(AssociationReason.EXACT_ALIAS_AND_UNIT,
                "GLUCOSE_SERUM_PLASMA"), association);
        verify(catalog).findActiveByNormalizedAlias("GLUCOSA");
    }

    @Test
    void explainsAMatchThatRequiredControlledNormalization() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        when(catalog.findActiveByNormalizedAlias("GLUCOSA EN SANGRE")).thenReturn(List.of(glucose()));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog)
                .match(" Glucosa en sangre: ", " mg / dL ");

        assertEquals(BiomarkerAssociation.matched(AssociationReason.NORMALIZED_ALIAS_AND_UNIT,
                "GLUCOSE_SERUM_PLASMA"), association);
    }

    @Test
    void recognizesConfiguredTshUnitVariantsWithoutConvertingTheValue() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition tsh = definition("TSH_SERUM_PLASMA", "TSH", List.of("TSH"), List.of(
                new BiomarkerUnit("µUI/mL", "m[IU]/L", "m[IU]/L"),
                new BiomarkerUnit("mUI/L", "m[IU]/L", "m[IU]/L")));
        when(catalog.findActiveByNormalizedAlias("TSH")).thenReturn(List.of(tsh));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog).match("TSH", "µUI/mL");

        assertEquals(BiomarkerAssociation.matched(AssociationReason.EXACT_ALIAS_AND_UNIT,
                "TSH_SERUM_PLASMA"), association);
    }

    @Test
    void distinguishesUnknownNamesFromIncompatibleOrMissingUnits() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        when(catalog.findActiveByNormalizedAlias("GLUCOSA")).thenReturn(List.of(glucose()));
        BiomarkerMatcher matcher = new BiomarkerMatcher(catalog);

        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH),
                matcher.match("Uremia", "mg/dL"));
        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_UNIT),
                matcher.match("Glucosa", null));
        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_UNIT),
                matcher.match("Glucosa", "mmol/L"));
        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH),
                matcher.match(null, "mg/dL"));
    }

    @Test
    void keepsEveryCompatibleCandidateWhenTheNameIsAmbiguous() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition second = definition("OTHER_GLUCOSE", "Otra glucosa", List.of("Glucosa"),
                List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
        when(catalog.findActiveByNormalizedAlias("GLUCOSA")).thenReturn(List.of(glucose(), second));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog).match("Glucosa", "mg/dL");

        assertEquals(BiomarkerAssociation.ambiguous(AssociationReason.MULTIPLE_CATALOG_MATCHES,
                List.of("GLUCOSE_SERUM_PLASMA", "OTHER_GLUCOSE")), association);
    }

    @Test
    void usesTheCatalogRuleForAnInsufficientlySpecificName() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerAssociation ambiguity = BiomarkerAssociation.ambiguous(
                AssociationReason.INSUFFICIENT_SPECIFICITY, List.of("FREE_T4_SERUM_PLASMA"));
        when(catalog.findAmbiguousAssociationByNormalizedAlias("T4")).thenReturn(Optional.of(ambiguity));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog).match("T4", "ng/dL");

        assertEquals(ambiguity, association);
        verify(catalog).findAmbiguousAssociationByNormalizedAlias("T4");
    }

    @Test
    void rejectsAConfiguredBloodBiomarkerWhenTheNameDeclaresUrineContext() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition hemoglobin = definition("HEMOGLOBIN_BLOOD", "Hemoglobina",
                List.of("Hemoglobina"), List.of(new BiomarkerUnit("g/dL", "g/dL", "g/dL")));
        when(catalog.findActiveByNormalizedAlias("HEMOGLOBINA")).thenReturn(List.of(hemoglobin));
        when(catalog.findIncompatibleContextMarkers()).thenReturn(List.of("EN ORINA", "ORINA"));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog)
                .match("Hemoglobina en orina", "g/dL");

        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_CONTEXT), association);
    }

    @Test
    void appliesConfiguredContextMarkersToEveryCatalogBiomarker() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        when(catalog.findActiveByNormalizedAlias("GLUCOSA")).thenReturn(List.of(glucose()));
        when(catalog.findIncompatibleContextMarkers()).thenReturn(List.of("EN ORINA", "ORINA"));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog)
                .match("Glucosa en orina", "mg/dL");

        assertEquals(BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_CONTEXT), association);
    }

    @Test
    void matchesAUnitlessCatalogEntryOnlyWhenTheResultHasNoUnit() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition unitless = definition("UNITLESS", "Resultado", List.of("Resultado"), List.of());
        when(catalog.findActiveByNormalizedAlias("RESULTADO")).thenReturn(List.of(unitless));

        BiomarkerAssociation association = new BiomarkerMatcher(catalog).match("Resultado", null);

        assertEquals(BiomarkerAssociation.matched(AssociationReason.ALIAS_WITHOUT_UNIT, "UNITLESS"),
                association);
    }

    private static BiomarkerDefinition glucose() {
        return definition("GLUCOSE_SERUM_PLASMA", "Glucosa",
                List.of("Glucemia", "Glucosa", "Glucosa en sangre"), List.of(
                        new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL"),
                        new BiomarkerUnit("mg / dL", "mg/dL", "mg/dL")));
    }

    private static BiomarkerDefinition definition(String code, String displayName, List<String> aliases,
                                                  List<BiomarkerUnit> units) {
        return new BiomarkerDefinition(code, displayName, "http://loinc.org", "2345-7", "2.83",
                "Test term", "MCnc", "Ser/Plas", "Qn", null, true, aliases, units);
    }
}
