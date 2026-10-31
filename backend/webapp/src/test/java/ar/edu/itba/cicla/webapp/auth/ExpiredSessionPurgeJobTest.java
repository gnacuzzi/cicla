package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.SessionDao;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.*;

class ExpiredSessionPurgeJobTest {
    private static final Instant NOW = Instant.parse("2026-10-31T12:00:00Z");
    private static final Clock CLOCK = Clock.fixed(NOW, ZoneOffset.UTC);

    @Test
    void purgesSeveralBatchesWithOneCutoffAndStopsAfterAPartialBatch() {
        var sessions = mock(SessionDao.class);
        when(sessions.deleteExpiredBefore(NOW, 2)).thenReturn(2, 2, 1);
        var job = new ExpiredSessionPurgeJob(sessions, CLOCK, 2, 5);

        assertEquals(5, job.purgeExpiredSessions(NOW));
        verify(sessions, times(3)).deleteExpiredBefore(NOW, 2);
    }

    @Test
    void capsTheWorkPerformedByOneExecution() {
        var sessions = mock(SessionDao.class);
        when(sessions.deleteExpiredBefore(NOW, 2)).thenReturn(2);
        var job = new ExpiredSessionPurgeJob(sessions, CLOCK, 2, 3);

        assertEquals(6, job.purgeExpiredSessions(NOW));
        verify(sessions, times(3)).deleteExpiredBefore(NOW, 2);
    }

    @Test
    void repeatedExecutionDoesNothingWhenNoExpiredSessionsRemain() {
        var sessions = mock(SessionDao.class);
        when(sessions.deleteExpiredBefore(NOW, 10)).thenReturn(1, 0);
        var job = new ExpiredSessionPurgeJob(sessions, CLOCK, 10, 2);

        assertEquals(1, job.purgeExpiredSessions(NOW));
        assertEquals(0, job.purgeExpiredSessions(NOW));
    }

    @Test
    void rejectsUnboundedConfigurationValues() {
        var sessions = mock(SessionDao.class);
        assertThrows(IllegalArgumentException.class,
                () -> new ExpiredSessionPurgeJob(sessions, CLOCK, 0, 1));
        assertThrows(IllegalArgumentException.class,
                () -> new ExpiredSessionPurgeJob(sessions, CLOCK, 1, 0));
    }
}
