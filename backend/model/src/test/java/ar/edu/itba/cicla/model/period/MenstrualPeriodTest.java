package ar.edu.itba.cicla.model.period;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class MenstrualPeriodTest {
    @Test
    void includesTheStartAndHandlesLeapDay() {
        var period = new MenstrualPeriod(1L, 1L, LocalDate.of(2024, 2, 27), 5);
        assertEquals(LocalDate.of(2024, 3, 2), period.endDate());
    }

    @Test
    void canExtendAcrossYearBoundaryAndShortenToOneDay() {
        var period = new MenstrualPeriod(1L, 1L, LocalDate.of(2026, 12, 30), 5);
        assertEquals(7, period.endingOn(LocalDate.of(2027, 1, 5)).durationDays());
        assertEquals(1, period.endingOn(period.startDate()).durationDays());
        assertEquals(5, period.durationDays());
    }
}
