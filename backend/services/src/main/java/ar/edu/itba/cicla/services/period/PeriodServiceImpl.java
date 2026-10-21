package ar.edu.itba.cicla.services.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
@Service
public class PeriodServiceImpl implements PeriodService {
    private static final int DEFAULT_DURATION_DAYS = 5;
    private final PeriodDao dao;
    public PeriodServiceImpl(PeriodDao dao) { this.dao = dao; }
    @Override public List<MenstrualPeriod> list(long patientId) { return dao.findByPatientId(patientId); }

    @Override
    public MenstrualPeriod create(long patientId, LocalDate startDate) {
        if (startDate == null) throw new IllegalArgumentException("startDate is required");
        return dao.create(patientId, startDate, DEFAULT_DURATION_DAYS);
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
        return dao.findById(patientId, id).flatMap(period -> {
            var start = startDate == null ? period.startDate() : startDate;
            var end = endDate == null ? period.endDate() : endDate;
            var corrected = new MenstrualPeriod(id, patientId, start, 1).endingOn(end);
            var updated = startDate == null
                    ? dao.updateDuration(patientId, id, corrected.durationDays())
                    : dao.updateDates(patientId, id, start, corrected.durationDays());
            if (updated.isPresent()) dao.deleteUncoveredSymptoms(patientId, period.startDate(), period.endDate());
            return updated;
        });
    }

    @Override
    @Transactional
    public boolean delete(long patientId, long id) {
        return dao.findById(patientId, id).map(period -> {
            if (!dao.delete(patientId, id)) return false;
            dao.deleteUncoveredSymptoms(patientId, period.startDate(), period.endDate());
            return true;
        }).orElse(false);
    }
}
