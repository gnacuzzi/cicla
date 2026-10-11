package ar.edu.itba.cicla.services.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.LocalDate;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class PeriodDurationTest {
    @Test
    void assignsFiveDaysWithoutReceivingADurationFromThePatient() {
        var dao = mock(PeriodDao.class);
        var start = LocalDate.of(2026, 12, 30);
        when(dao.create(1L, start, 5)).thenReturn(new MenstrualPeriod(1L, 1L, start, 5));
        var period = new PeriodServiceImpl(dao).create(1L, start);
        assertEquals(LocalDate.of(2027, 1, 3), period.endDate());
        verify(dao).create(1L, start, 5);
    }

    @Test
    void missingStartDateDoesNotReachPersistence() {
        var dao = mock(PeriodDao.class);
        assertThrows(IllegalArgumentException.class, () -> new PeriodServiceImpl(dao).create(1L, null));
        verifyNoInteractions(dao);
    }

    @Test
    void earlierEndDateDoesNotReachUpdateAndLookupIsScopedToPatient() {
        var dao = mock(PeriodDao.class);
        var start = LocalDate.of(2026, 12, 30);
        when(dao.findById(2L, 7L)).thenReturn(Optional.of(new MenstrualPeriod(7L, 2L, start, 5)));
        assertThrows(IllegalArgumentException.class,
                () -> new PeriodServiceImpl(dao).updateEnd(2L, 7L, start.minusDays(1)));
        verify(dao).findById(2L, 7L);
        verifyNoMoreInteractions(dao);
    }
}
