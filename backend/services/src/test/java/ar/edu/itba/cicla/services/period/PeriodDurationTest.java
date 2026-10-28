package ar.edu.itba.cicla.services.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.LocalDate;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class PeriodDurationTest {
    private static final Clock CLOCK = Clock.fixed(Instant.parse("2030-01-01T12:00:00Z"), ZoneOffset.UTC);

    private PeriodServiceImpl service(PeriodDao dao) {
        return new PeriodServiceImpl(dao, CLOCK);
    }

    @Test
    void assignsFiveDaysWithoutReceivingADurationFromThePatient() {
        var dao = mock(PeriodDao.class);
        var start = LocalDate.of(2026, 12, 30);
        when(dao.create(1L, start, 5)).thenReturn(new MenstrualPeriod(1L, 1L, start, 5));
        when(dao.findByPatientId(1L)).thenReturn(List.of());
        var period = service(dao).create(1L, start);
        assertEquals(LocalDate.of(2027, 1, 3), period.endDate());
        verify(dao).create(1L, start, 5);
    }

    @Test
    void missingStartDateDoesNotReachPersistence() {
        var dao = mock(PeriodDao.class);
        assertThrows(IllegalArgumentException.class, () -> service(dao).create(1L, null));
        verifyNoInteractions(dao);
    }

    @Test
    void earlierEndDateDoesNotReachUpdateAndLookupIsScopedToPatient() {
        var dao = mock(PeriodDao.class);
        var start = LocalDate.of(2026, 12, 30);
        when(dao.findById(2L, 7L)).thenReturn(Optional.of(new MenstrualPeriod(7L, 2L, start, 5)));
        assertThrows(IllegalArgumentException.class,
                () -> service(dao).updateEnd(2L, 7L, start.minusDays(1)));
        verify(dao).lockPatient(2L);
        verify(dao).findById(2L, 7L);
        verifyNoMoreInteractions(dao);
    }
}
