package ar.edu.itba.cicla.services.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.period.PeriodRange;
import java.time.Clock;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class PeriodServiceImpl implements PeriodService {
    private static final int DEFAULT_DURATION_DAYS = 5;
    private final PeriodDao dao;
    private final Clock clock;

    public PeriodServiceImpl(PeriodDao dao, Clock clock) {
        this.dao = dao;
        this.clock = clock;
    }

    @Override
    public List<MenstrualPeriod> list(long patientId) {
        return dao.findByPatientId(patientId);
    }

    @Override
    public List<MenstrualPeriod> list(long patientId, LocalDate from, LocalDate to) {
        if ((from == null) != (to == null)) {
            throw new IllegalArgumentException("from and to must be provided together");
        }
        if (from == null) return list(patientId);
        if (from.isAfter(to)) throw new IllegalArgumentException("from must not be after to");
        var interval = new PeriodRange(from, to);
        return dao.findByPatientId(patientId).stream()
                .filter(period -> period.range().overlaps(interval))
                .toList();
    }

    @Override
    @Transactional
    public MenstrualPeriod create(long patientId, LocalDate startDate) {
        if (startDate == null) throw new IllegalArgumentException("startDate is required");
        var range = new PeriodRange(startDate, startDate.plusDays(DEFAULT_DURATION_DAYS - 1L));
        validateNotFuture(range);
        dao.lockPatient(patientId);
        rejectOverlap(range, dao.findByPatientId(patientId), null);
        return dao.create(patientId, startDate, DEFAULT_DURATION_DAYS);
    }

    @Override
    @Transactional
    public List<MenstrualPeriod> replaceAll(long patientId, List<PeriodRange> periods) {
        var desired = validateDesired(periods);
        dao.lockPatient(patientId);
        var existing = dao.findByPatientId(patientId).stream()
                .sorted(Comparator.comparing(MenstrualPeriod::startDate))
                .toList();
        var retained = new HashSet<Long>();
        var merged = new HashSet<Long>();
        var updates = new ArrayList<Update>();
        var creates = new ArrayList<PeriodRange>();

        for (var range : desired) {
            var overlapping = existing.stream()
                    .filter(period -> !retained.contains(period.id()))
                    .filter(period -> period.range().overlaps(range))
                    .toList();
            if (overlapping.isEmpty()) {
                creates.add(range);
                continue;
            }
            var kept = overlapping.getFirst();
            retained.addAll(overlapping.stream().map(MenstrualPeriod::id).toList());
            overlapping.stream().skip(1).map(MenstrualPeriod::id).forEach(merged::add);
            if (!kept.range().equals(range)) updates.add(new Update(kept.id(), range));
        }

        var deletes = existing.stream()
                .filter(period -> !retained.contains(period.id()) || merged.contains(period.id()))
                .toList();
        deletes.forEach(period -> dao.delete(patientId, period.id()));
        updates.forEach(update -> dao.updateDates(patientId, update.id(),
                update.range().startDate(), update.range().durationDays()));
        creates.forEach(range -> dao.create(patientId, range.startDate(), range.durationDays()));
        // Symptoms are registered by date, independently of periods, so they are kept.
        return dao.findByPatientId(patientId);
    }

    @Override
    @Transactional
    public Optional<MenstrualPeriod> updateEnd(long patientId, long id, LocalDate endDate) {
        if (endDate == null) throw new IllegalArgumentException("endDate is required");
        return update(patientId, id, null, endDate);
    }

    @Override
    @Transactional
    public Optional<MenstrualPeriod> update(long patientId, long id, LocalDate startDate, LocalDate endDate) {
        if (startDate == null && endDate == null) throw new IllegalArgumentException("A date is required");
        dao.lockPatient(patientId);
        return dao.findById(patientId, id).flatMap(period -> {
            var range = new PeriodRange(
                    startDate == null ? period.startDate() : startDate,
                    endDate == null ? period.endDate() : endDate);
            validateNotFuture(range);
            rejectOverlap(range, dao.findByPatientId(patientId), id);
            return startDate == null
                    ? dao.updateDuration(patientId, id, range.durationDays())
                    : dao.updateDates(patientId, id, range.startDate(), range.durationDays());
        });
    }

    @Override
    @Transactional
    public boolean delete(long patientId, long id) {
        dao.lockPatient(patientId);
        // The period's symptoms stay: they belong to their dates, not to the period.
        return dao.findById(patientId, id).map(period -> dao.delete(patientId, id)).orElse(false);
    }

    private List<PeriodRange> validateDesired(List<PeriodRange> periods) {
        if (periods == null) throw new IllegalArgumentException("periods is required");
        var desired = new ArrayList<>(periods);
        if (desired.stream().anyMatch(java.util.Objects::isNull)) {
            throw new IllegalArgumentException("periods must not contain null values");
        }
        desired.sort(Comparator.comparing(PeriodRange::startDate));
        for (int i = 0; i < desired.size(); i++) {
            validateNotFuture(desired.get(i));
            if (i > 0 && desired.get(i - 1).overlaps(desired.get(i))) {
                throw new IllegalArgumentException("periods must not overlap");
            }
        }
        return List.copyOf(desired);
    }

    private void validateNotFuture(PeriodRange range) {
        if (range.startDate().isAfter(LocalDate.now(clock))) {
            throw new IllegalArgumentException("startDate must not be in the future");
        }
    }

    private static void rejectOverlap(PeriodRange range, List<MenstrualPeriod> periods, Long ignoredId) {
        boolean overlaps = periods.stream()
                .filter(period -> ignoredId == null || period.id() != ignoredId)
                .anyMatch(period -> period.range().overlaps(range));
        if (overlaps) throw new IllegalArgumentException("periods must not overlap");
    }

    private record Update(long id, PeriodRange range) {}
}
