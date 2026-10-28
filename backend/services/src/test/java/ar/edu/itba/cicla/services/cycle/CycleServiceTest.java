package ar.edu.itba.cicla.services.cycle;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import ar.edu.itba.cicla.model.cycle.CyclePhase;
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
    private final SymptomDao symptoms = mock(SymptomDao.class);
    private final Clock clock = Clock.fixed(Instant.parse("2026-10-21T15:00:00Z"), ZoneId.of("America/Argentina/Buenos_Aires"));
    private final CycleServiceImpl service = new CycleServiceImpl(dao, symptoms, clock);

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
        assertEquals(List.of(cycle("2026-09-01", "2026-09-30")), new CycleServiceImpl(dao, symptoms, nearMidnight).recentCompleted(42L));
    }

    @Test
    void summaryHasNoCurrentOrCompletedDataWithoutPeriods() {
        when(dao.findByPatientId(42L)).thenReturn(List.of());

        var summary = service.summary(42L);

        assertEquals(CyclePhase.NO_DATA, summary.phase());
        assertNull(summary.currentCycleStartDate());
        assertNull(summary.currentPeriodEndDate());
        assertNull(summary.currentCycleDay());
        assertNull(summary.averageCycleDays());
        assertNull(summary.lastCycleDays());
    }

    @Test
    void summaryDescribesTheCurrentMenstruationWithoutInventingCycleStats() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(
                new MenstrualPeriod(7L, 42L, LocalDate.of(2026, 10, 20), 5),
                period("2026-10-22")));

        var summary = service.summary(42L);

        assertEquals(CyclePhase.MENSTRUATION, summary.phase());
        assertEquals(LocalDate.of(2026, 10, 20), summary.currentCycleStartDate());
        assertEquals(LocalDate.of(2026, 10, 24), summary.currentPeriodEndDate());
        assertEquals(2, summary.currentCycleDay());
        assertNull(summary.averageCycleDays());
        assertNull(summary.lastCycleDays());
    }

    @Test
    void summaryCalculatesCurrentDayLastCycleAndRoundedAverageFromThreeRecentCycles() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(
                period("2026-08-30"), period("2026-10-22"), period("2026-10-26"),
                period("2026-09-28"), period("2026-08-01"), period("2026-07-04"),
                period("2026-06-01")));

        var summary = service.summary(42L);

        assertEquals(CyclePhase.CYCLE, summary.phase());
        assertEquals(LocalDate.of(2026, 9, 28), summary.currentCycleStartDate());
        assertEquals(LocalDate.of(2026, 10, 2), summary.currentPeriodEndDate());
        assertEquals(24, summary.currentCycleDay());
        assertEquals(29, summary.averageCycleDays());
        assertEquals(29, summary.lastCycleDays());
    }
    @Test
    void completedSummaryUsesActualCycleRangeAndCountsDistinctDaysPerNormalizedSymptom() {
        var start = LocalDate.of(2026, 9, 1);
        var end = LocalDate.of(2026, 9, 30);
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-01"), period("2026-09-01")));
        var records = List.of(
                new SymptomRecord(1, 42, end, " CANSANCIO "),
                new SymptomRecord(2, 42, start, "Cansancio"),
                new SymptomRecord(3, 42, start, " cansancio "),
                new SymptomRecord(4, 42, start, "Dolor   de cabeza"),
                new SymptomRecord(5, 42, start, "Náuseas"));
        when(symptoms.findInRange(42L, start, end)).thenReturn(records);
        var summary = service.symptoms(42L, start).orElseThrow();
        assertEquals(end, summary.endDate());
        assertEquals(end, summary.throughDate());
        assertEquals(records, summary.symptoms());
        assertEquals(List.of(new SymptomFrequency("CANSANCIO", 2),
                new SymptomFrequency("Dolor de cabeza", 1), new SymptomFrequency("Náuseas", 1)), summary.frequencies());
        verify(symptoms).findInRange(42L, start, end);
        verifyNoMoreInteractions(symptoms);
    }

    @Test
    void currentSummaryEndsObservationTodayWithoutAFinishDate() {
        var start = LocalDate.of(2026, 10, 1);
        var today = LocalDate.of(2026, 10, 21);
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-22"), period("2026-10-01")));
        when(symptoms.findInRange(42L, start, today)).thenReturn(List.of());
        var summary = service.symptoms(42L, start).orElseThrow();
        assertNull(summary.endDate());
        assertEquals(today, summary.throughDate());
        assertTrue(summary.frequencies().isEmpty());
        verify(symptoms).findInRange(42L, start, today);
    }

    @Test
    void unknownAndFutureStartsDoNotReadAnySymptoms() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-22"), period("2026-10-01")));
        assertTrue(service.symptoms(42L, LocalDate.of(2026, 9, 1)).isEmpty());
        assertTrue(service.symptoms(42L, LocalDate.of(2026, 10, 22)).isEmpty());
        verifyNoInteractions(symptoms);
    }

    @Test
    void cycleSummaryCanSpanYearAndLeapBoundaries() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2024-03-01"), period("2023-12-31")));
        var start = LocalDate.of(2023, 12, 31);
        var end = LocalDate.of(2024, 2, 29);
        when(symptoms.findInRange(42L, start, end)).thenReturn(List.of());
        assertEquals(end, service.symptoms(42L, start).orElseThrow().endDate());
        verify(symptoms).findInRange(42L, start, end);
    }

    @Test
    void singleDayCycleUsesInclusiveRange() {
        when(dao.findByPatientId(42L)).thenReturn(List.of(period("2026-10-21"), period("2026-10-20")));
        var day = LocalDate.of(2026, 10, 20);
        when(symptoms.findInRange(42L, day, day)).thenReturn(List.of());
        assertEquals(day, service.symptoms(42L, day).orElseThrow().endDate());
        verify(symptoms).findInRange(42L, day, day);
    }
}
