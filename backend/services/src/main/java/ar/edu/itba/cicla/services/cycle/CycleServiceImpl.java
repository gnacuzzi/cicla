package ar.edu.itba.cicla.services.cycle;

import ar.edu.itba.cicla.interfaces.cycle.CycleService;
import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.cycle.CycleSymptoms;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.symptom.SymptomText;
import java.time.Clock;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Set;
import java.util.Optional;
import java.util.stream.IntStream;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.annotation.Isolation;

@Service
public class CycleServiceImpl implements CycleService {
    private static final int RECENT_CYCLES = 3;
    private final PeriodDao periods;
    private final SymptomDao symptoms;
    private final Clock clock;

    public CycleServiceImpl(PeriodDao periods, SymptomDao symptoms, Clock clock) {
        this.periods = periods;
        this.symptoms = symptoms;
        this.clock = clock;
    }

    @Override
    public List<MenstrualCycle> recentCompleted(long patientId) {
        LocalDate today = LocalDate.now(clock);
        var starts = starts(patientId, today).stream().limit(RECENT_CYCLES + 1L).toList();
        // Each newer start closes the preceding cycle; the newest one remains open.
        return IntStream.range(1, starts.size())
                .mapToObj(index -> new MenstrualCycle(starts.get(index), starts.get(index - 1).minusDays(1)))
                .toList();
    }

    @Override
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Optional<CycleSymptoms> symptoms(long patientId, LocalDate startDate) {
        LocalDate today = LocalDate.now(clock);
        var starts = starts(patientId, today);
        int index = starts.indexOf(startDate);
        if (index < 0) return Optional.empty();
        LocalDate endDate = index == 0 ? null : starts.get(index - 1).minusDays(1);
        LocalDate throughDate = endDate == null ? today : endDate;
        var records = symptoms.findInRange(patientId, startDate, throughDate);
        Map<String, Set<LocalDate>> days = new HashMap<>();
        Map<String, String> labels = new HashMap<>();
        for (var record : records) {
            String key = SymptomText.key(record.symptom());
            labels.putIfAbsent(key, SymptomText.normalize(record.symptom()));
            days.computeIfAbsent(key, ignored -> new HashSet<>()).add(record.date());
        }
        var frequencies = days.entrySet().stream()
                .map(entry -> new SymptomFrequency(labels.get(entry.getKey()), entry.getValue().size()))
                .sorted(Comparator.comparingInt(SymptomFrequency::days).reversed()
                        .thenComparing(frequency -> SymptomText.key(frequency.symptom())))
                .toList();
        return Optional.of(new CycleSymptoms(startDate, endDate, throughDate, records, frequencies));
    }

    private List<LocalDate> starts(long patientId, LocalDate today) {
        return periods.findByPatientId(patientId).stream()
                .map(MenstrualPeriod::startDate)
                .filter(start -> !start.isAfter(today))
                .distinct().sorted(Comparator.reverseOrder()).toList();
    }
}
