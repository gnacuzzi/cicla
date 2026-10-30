package ar.edu.itba.cicla.services.study;

import java.util.Set;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class StudyNamePolicyTest {
    @Test
    void keepsOriginalSpellingAndUnicodeWhenAvailable() {
        String original = "  Ecografi\u0301a 🩺.pdf  ";
        assertEquals(original, StudyNamePolicy.availableInitialName(original, ignored -> false));
    }

    @Test
    void usesFirstAvailableSuffixStartingAtTwo() {
        var occupied = Set.of("Control.pdf", "Control.pdf (2)", "Control.pdf (3)", "Control.pdf (5)");
        assertEquals("Control.pdf (4)", StudyNamePolicy.availableInitialName("Control.pdf", occupied::contains));
    }

    @Test
    void truncatesOriginalForEachSuffixWithoutAccumulatingSuffixes() {
        String original = "x".repeat(251) + ".pdf";
        String expected = original.substring(0, 250) + " (10)";
        assertEquals(255, expected.length());
        assertEquals(expected, StudyNamePolicy.availableInitialName(original,
                name -> !name.equals(expected)));
    }

    @Test
    void doesNotSplitSurrogatePairAtTruncationBoundary() {
        String original = "x".repeat(250) + "🩺" + "pdf";
        String expected = "x".repeat(250) + " (2)";
        assertEquals(expected, StudyNamePolicy.availableInitialName(original, original::equals));
        assertFalse(Character.isSurrogate(expected.charAt(250)));
    }

    @Test
    void startsAtTwoEvenIfOriginalAlreadyContainsASuffix() {
        String original = "Control.pdf (2)";
        assertEquals("Control.pdf (2) (2)",
                StudyNamePolicy.availableInitialName(original, original::equals));
    }
}
