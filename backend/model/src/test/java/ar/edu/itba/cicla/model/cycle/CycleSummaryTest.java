package ar.edu.itba.cicla.model.cycle;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class CycleSummaryTest {
    @Test
    void noDataCannotContainCurrentCycleValues() {
        assertThrows(IllegalArgumentException.class, () -> new CycleSummary(CyclePhase.NO_DATA,
                LocalDate.of(2026, 10, 1), null, null, null, null));
    }

    @Test
    void currentCycleRequiresCompleteDataAndStatisticsComeAsAPair() {
        assertThrows(IllegalArgumentException.class, () -> new CycleSummary(CyclePhase.CYCLE,
                LocalDate.of(2026, 10, 1), null, 21, null, null));
        assertThrows(IllegalArgumentException.class, () -> new CycleSummary(CyclePhase.CYCLE,
                LocalDate.of(2026, 10, 1), LocalDate.of(2026, 10, 5), 21, 29, null));
    }
}
