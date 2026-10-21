package ar.edu.itba.cicla.services.cycle;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class CycleServiceTest {
    private final PeriodDao dao = mock(PeriodDao.class);
    private final Clock clock = Clock.fixed(Instant.parse("2026-10-21T15:00:00Z"), ZoneId.of("America/Argentina/Buenos_Aires"));
    private final CycleServiceImpl service = new CycleServiceImpl(dao, clock);

    private MenstrualPeriod period(String start) {
        return new MenstrualPeriod(7L, 42L, LocalDate.parse(start), 5);
    }

    private MenstrualCycle cycle(String start, String end) {
        return new MenstrualCycle(LocalDate.parse(start), LocalDate.parse(end));
    }

    @ParameterizedTest
    @ValueSource(ints = {0, 1})
    void fewerThanTwoStartsHaveNoCompletedCycles(int count) {
        when(dao.findByPatientId(42L)).thenReturn(count == 0 ? List.of() : List.of(period("2026-10-01")));
        assertTrue(service.recentCompleted(42L).isEmpty());
        verify(dao).findByPatientId(42L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void returnsOnlyThreeMostRecentCompletedCyclesInDescendingOrder() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-07-01"), period("2026-10-01"),
                period("2026-06-01"), period("2026-08-01"), period("2026-09-01")));
        assertEquals(List.of(cycle("2026-09-01", "2026-09-30"), cycle("2026-08-01", "2026-08-31"),
                cycle("2026-07-01", "2026-07-31")), service.recentCompleted(42L));
        verify(dao).findByPatientId(42L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void returnsAvailableCyclesWithoutInventingDatesOrUsingBleedingDuration() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-01"),
                new MenstrualPeriod(8L, 42L, LocalDate.of(2026, 9, 1), 1)));
        assertEquals(List.of(cycle("2026-09-01", "2026-09-30")), service.recentCompleted(42L));
    }

    @Test
    void ignoresFutureStartsAndDeduplicatesBeforeApplyingTheLimit() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-22"), period("2026-10-01"),
                period("2026-10-01"), period("2026-09-01"), period("2026-09-01"),
                period("2026-08-01"), period("2026-07-01"), period("2026-06-01")));
        assertEquals(List.of(cycle("2026-09-01", "2026-09-30"), cycle("2026-08-01", "2026-08-31"),
                cycle("2026-07-01", "2026-07-31")), service.recentCompleted(42L));
    }

    @Test
    void aStartTodayClosesThePreviousCycleAndCanProduceASingleDayCycle() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-21"), period("2026-10-20")));
        assertEquals(List.of(cycle("2026-10-20", "2026-10-20")), service.recentCompleted(42L));
    }

    @Test
    void handlesLeapDaysAndYearBoundaries() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2024-03-01"), period("2024-02-01"),
                period("2024-01-01"), period("2023-12-01")));
        assertEquals(List.of(cycle("2024-02-01", "2024-02-29"), cycle("2024-01-01", "2024-01-31"),
                cycle("2023-12-01", "2023-12-31")), service.recentCompleted(42L));
    }

    @Test
    void usesTheInjectedBuenosAiresDateNearUtcMidnight() {
        var nearMidnight = Clock.fixed(Instant.parse("2026-10-22T01:30:00Z"), ZoneId.of("America/Argentina/Buenos_Aires"));
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-22"), period("2026-10-01"), period("2026-09-01")));
        assertEquals(List.of(cycle("2026-09-01", "2026-09-30")), new CycleServiceImpl(dao, nearMidnight).recentCompleted(42L));
    }
}
