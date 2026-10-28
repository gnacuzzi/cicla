package ar.edu.itba.cicla.model.period;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class PeriodRangeTest {
    @Test
    void durationIsInclusiveAcrossMonths() {
        var range = new PeriodRange(LocalDate.of(2028, 2, 28), LocalDate.of(2028, 3, 1));
        assertEquals(3, range.durationDays());
    }

    @Test
    void rejectsMissingOrReversedDates() {
        var date = LocalDate.of(2026, 10, 1);
        assertThrows(IllegalArgumentException.class, () -> new PeriodRange(null, date));
        assertThrows(IllegalArgumentException.class, () -> new PeriodRange(date, null));
        assertThrows(IllegalArgumentException.class, () -> new PeriodRange(date, date.minusDays(1)));
    }

    @Test
    void touchingRangesOverlapButAdjacentRangesDoNot() {
        var range = new PeriodRange(LocalDate.of(2026, 10, 1), LocalDate.of(2026, 10, 5));
        assertTrue(range.overlaps(new PeriodRange(LocalDate.of(2026, 10, 5), LocalDate.of(2026, 10, 8))));
        assertFalse(range.overlaps(new PeriodRange(LocalDate.of(2026, 10, 6), LocalDate.of(2026, 10, 8))));
    }
}
