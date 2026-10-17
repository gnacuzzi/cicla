package ar.edu.itba.cicla.model.analysis;

import java.util.List;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class BiomarkerAssociationTest {
    @Test
    void createsValidMatchedAmbiguousAndUnmatchedDecisions() {
        assertEquals(AssociationStatus.MATCHED,
                BiomarkerAssociation.matched(AssociationReason.EXACT_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA")
                        .status());
        assertEquals(List.of("FREE_T4_SERUM_PLASMA"),
                BiomarkerAssociation.ambiguous(AssociationReason.INSUFFICIENT_SPECIFICITY,
                        List.of("FREE_T4_SERUM_PLASMA")).candidateCodes());
        assertEquals(AssociationStatus.UNMATCHED,
                BiomarkerAssociation.unmatched(AssociationReason.INCOMPATIBLE_UNIT).status());
    }

    @Test
    void rejectsAStatusWithAnIncompatibleReason() {
        assertThrows(IllegalArgumentException.class,
                () -> BiomarkerAssociation.matched(AssociationReason.NO_CATALOG_MATCH,
                        "GLUCOSE_SERUM_PLASMA"));
        assertThrows(IllegalArgumentException.class,
                () -> BiomarkerAssociation.ambiguous(AssociationReason.INCOMPATIBLE_UNIT, List.of()));
        assertThrows(IllegalArgumentException.class,
                () -> BiomarkerAssociation.unmatched(AssociationReason.MULTIPLE_CATALOG_MATCHES));
    }

    @Test
    void rejectsSelectedOrRepeatedCandidatesInInvalidStates() {
        assertThrows(IllegalArgumentException.class,
                () -> new BiomarkerAssociation(AssociationStatus.AMBIGUOUS,
                        AssociationReason.MULTIPLE_CATALOG_MATCHES, "GLUCOSE_SERUM_PLASMA", List.of()));
        assertThrows(IllegalArgumentException.class,
                () -> BiomarkerAssociation.ambiguous(AssociationReason.MULTIPLE_CATALOG_MATCHES,
                        List.of("GLUCOSE_SERUM_PLASMA", "GLUCOSE_SERUM_PLASMA")));
    }
}
