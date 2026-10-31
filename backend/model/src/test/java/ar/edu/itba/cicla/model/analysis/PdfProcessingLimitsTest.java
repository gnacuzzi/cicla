package ar.edu.itba.cicla.model.analysis;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import static org.junit.jupiter.api.Assertions.*;

class PdfProcessingLimitsTest {
    @ParameterizedTest
    @ValueSource(ints = {0, 1, 2, 3, 4, 5})
    void everyLimitMustBePositive(int index) {
        for (int invalid : new int[]{0, -1}) {
            int[] values = {1, 1, 1, 1, 1, 1};
            values[index] = invalid;
            assertThrows(IllegalArgumentException.class, () -> new PdfProcessingLimits(
                    values[0], values[1], values[2], values[3], values[4], values[5]));
        }
    }
}
