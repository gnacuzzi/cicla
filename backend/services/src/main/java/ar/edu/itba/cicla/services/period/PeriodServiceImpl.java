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
        return dao.findById(patientId, id).flatMap(period ->
                dao.updateDuration(patientId, id, period.endingOn(endDate).durationDays()));
    }
}
