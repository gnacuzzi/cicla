package ar.edu.itba.cicla.services.cycle;

import ar.edu.itba.cicla.interfaces.cycle.CycleService;
import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.Clock;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.stream.IntStream;
import org.springframework.stereotype.Service;

@Service
public class CycleServiceImpl implements CycleService {
    private static final int RECENT_CYCLES = 3;
    private final PeriodDao periods;
    private final Clock clock;

    public CycleServiceImpl(PeriodDao periods, Clock clock) {
        this.periods = periods;
        this.clock = clock;
    }

    @Override
    public List<MenstrualCycle> recentCompleted(long patientId) {
        LocalDate today = LocalDate.now(clock);
        var starts = periods.findByPatientId(patientId).stream()
                .map(MenstrualPeriod::startDate)
                .filter(start -> !start.isAfter(today))
                .distinct()
                .sorted(Comparator.reverseOrder())
                .limit(RECENT_CYCLES + 1L)
                .toList();
        // Each newer start closes the preceding cycle; the newest one remains open.
        return IntStream.range(1, starts.size())
                .mapToObj(index -> new MenstrualCycle(starts.get(index), starts.get(index - 1).minusDays(1)))
                .toList();
    }
}
