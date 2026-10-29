package ar.edu.itba.cicla.services.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.period.PeriodRange;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.transaction.annotation.Transactional;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class PeriodReplacementTest {
    private final Clock clock = Clock.fixed(Instant.parse("2026-10-28T12:00:00Z"), ZoneOffset.UTC);

    @Test
    void replacementIsDeclaredTransactional() throws Exception {
        var method = PeriodServiceImpl.class.getMethod("replaceAll", long.class, List.class);
        assertNotNull(method.getAnnotation(Transactional.class));
    }

    @Test
    void validatesTheCompleteDesiredStateBeforeLockingOrWriting() {
        var dao = mock(PeriodDao.class);
        var service = new PeriodServiceImpl(dao, clock);
        var first = range("2026-10-01", "2026-10-05");
        var overlapping = range("2026-10-05", "2026-10-08");

        assertThrows(IllegalArgumentException.class,
                () -> service.replaceAll(1L, List.of(first, overlapping)));
        assertThrows(IllegalArgumentException.class,
                () -> service.replaceAll(1L, List.of(range("2026-10-29", "2026-11-02"))));
        verifyNoInteractions(dao);
    }

    @Test
    void locksThenReconcilesMergesCreatesAndDeletes() {
        var dao = mock(PeriodDao.class);
        var service = new PeriodServiceImpl(dao, clock);
        var september = period(3, "2026-09-01", 5);
        var first = period(1, "2026-10-01", 3);
        var second = period(2, "2026-10-06", 3);
        var finalPeriods = List.of(period(4, "2026-10-20", 5), period(1, "2026-10-01", 8));
        when(dao.findByPatientId(1L))
                .thenReturn(List.of(second, september, first))
                .thenReturn(finalPeriods);

        var result = service.replaceAll(1L, List.of(
                range("2026-10-01", "2026-10-08"),
                range("2026-10-20", "2026-10-24")));

        assertEquals(finalPeriods, result);
        var order = inOrder(dao);
        order.verify(dao).lockPatient(1L);
        order.verify(dao).findByPatientId(1L);
        order.verify(dao).delete(1L, 3L);
        order.verify(dao).delete(1L, 2L);
        order.verify(dao).updateDates(1L, 1L, LocalDate.of(2026, 10, 1), 8);
        order.verify(dao).create(1L, LocalDate.of(2026, 10, 20), 5);
        order.verify(dao).findByPatientId(1L);
        // Replacing periods never touches symptoms; they belong to their dates.
        verifyNoMoreInteractions(dao);
    }

    @Test
    void createAndEditRejectOverlapsWhileHoldingThePatientLock() {
        var dao = mock(PeriodDao.class);
        var service = new PeriodServiceImpl(dao, clock);
        var saved = period(1, "2026-10-01", 5);
        var other = period(2, "2026-10-06", 3);
        when(dao.findByPatientId(1L)).thenReturn(List.of(saved, other));
        when(dao.findById(1L, 1L)).thenReturn(java.util.Optional.of(saved));

        assertThrows(IllegalArgumentException.class,
                () -> service.create(1L, LocalDate.of(2026, 10, 4)));
        assertThrows(IllegalArgumentException.class,
                () -> service.update(1L, 1L, LocalDate.of(2026, 10, 3), LocalDate.of(2026, 10, 7)));
        verify(dao, times(2)).lockPatient(1L);
        verify(dao, never()).create(anyLong(), any(), anyInt());
        verify(dao, never()).updateDates(anyLong(), anyLong(), any(), anyInt());
    }

    private static PeriodRange range(String start, String end) {
        return new PeriodRange(LocalDate.parse(start), LocalDate.parse(end));
    }

    private static MenstrualPeriod period(long id, String start, int days) {
        return new MenstrualPeriod(id, 1L, LocalDate.parse(start), days);
    }
}
