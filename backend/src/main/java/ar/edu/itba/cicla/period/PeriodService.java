package ar.edu.itba.cicla.period;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.stereotype.Service;

@Service
public class PeriodService {

    private static final long DEMO_PATIENT_ID = 1L;
    private static final int DEFAULT_DURATION_DAYS = 5;

    private final PeriodRepository periodRepository;

    public PeriodService(PeriodRepository periodRepository) {
        this.periodRepository = periodRepository;
    }

    public List<PeriodResponse> list() {
        return periodRepository.findByPatientId(DEMO_PATIENT_ID);
    }

    public PeriodResponse create(LocalDate startDate) {
        if (startDate == null) {
            throw new IllegalArgumentException("startDate is required");
        }

        return periodRepository.create(DEMO_PATIENT_ID, startDate, DEFAULT_DURATION_DAYS);
    }

    public Optional<PeriodResponse> updateEnd(long id, LocalDate endDate) {
        if (endDate == null) {
            throw new IllegalArgumentException("endDate is required");
        }
        return periodRepository.updateEnd(DEMO_PATIENT_ID, id, endDate);
    }
}
