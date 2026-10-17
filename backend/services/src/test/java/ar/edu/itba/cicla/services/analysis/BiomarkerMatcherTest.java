package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.util.List;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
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
    void matchesAConfiguredAliasAndCompatibleUnit() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition glucose = glucose();
        when(catalog.findActiveByNormalizedAlias("GLUCOSA EN SANGRE")).thenReturn(List.of(glucose));

        var match = new BiomarkerMatcher(catalog).match(" Glucosa en sangre: ", " mg / dL ").orElseThrow();

        assertEquals("GLUCOSE_SERUM_PLASMA", match.biomarker().code());
        assertEquals("mg/dL", match.normalizedUnit());
        assertEquals("mg/dL", match.unitKey());
        verify(catalog).findActiveByNormalizedAlias("GLUCOSA EN SANGRE");
    }

    @Test
    void recognizesConfiguredTshUnitVariantsWithoutConvertingTheValue() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition tsh = definition("TSH_SERUM_PLASMA", "TSH", List.of(
                new BiomarkerUnit("µUI/mL", "m[IU]/L", "m[IU]/L"),
                new BiomarkerUnit("mUI/L", "m[IU]/L", "m[IU]/L")));
        when(catalog.findActiveByNormalizedAlias("TSH")).thenReturn(List.of(tsh));

        var match = new BiomarkerMatcher(catalog).match("TSH", "µUI/mL").orElseThrow();

        assertEquals("m[IU]/L", match.normalizedUnit());
        assertEquals("m[IU]/L", match.unitKey());
    }

    @Test
    void doesNotMatchUnknownAliasesMissingUnitsOrIncompatibleUnits() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        when(catalog.findActiveByNormalizedAlias("GLUCOSA")).thenReturn(List.of(glucose()));

        BiomarkerMatcher matcher = new BiomarkerMatcher(catalog);

        assertTrue(matcher.match("Uremia", "mg/dL").isEmpty());
        assertTrue(matcher.match("Glucosa", null).isEmpty());
        assertTrue(matcher.match("Glucosa", "mmol/L").isEmpty());
        assertTrue(matcher.match(null, "mg/dL").isEmpty());
    }

    @Test
    void doesNotChooseWhenMoreThanOneCandidateIsCompatible() {
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BiomarkerDefinition first = glucose();
        BiomarkerDefinition second = definition("OTHER_GLUCOSE", "Otra glucosa",
                List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
        when(catalog.findActiveByNormalizedAlias("GLUCOSA")).thenReturn(List.of(first, second));

        assertTrue(new BiomarkerMatcher(catalog).match("Glucosa", "mg/dL").isEmpty());
    }

    private static BiomarkerDefinition glucose() {
        return definition("GLUCOSE_SERUM_PLASMA", "Glucosa", List.of(
                new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL"),
                new BiomarkerUnit("mg / dL", "mg/dL", "mg/dL")));
    }

    private static BiomarkerDefinition definition(String code, String displayName, List<BiomarkerUnit> units) {
        return new BiomarkerDefinition(code, displayName, "http://loinc.org", "2345-7", "2.83",
                "Test term", "MCnc", "Ser/Plas", "Qn", null, true, List.of(), units);
    }
}
