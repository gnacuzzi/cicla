package ar.edu.itba.cicla.period;

import java.time.LocalDate;

import org.springframework.stereotype.Service;

@Service
public class PeriodService {

    private static final long DEMO_PATIENT_ID = 1L;

    private final PeriodRepository periodRepository;

    public PeriodService(PeriodRepository periodRepository) {
        this.periodRepository = periodRepository;
    }

    public PeriodResponse create(LocalDate startDate) {
        if (startDate == null) {
            throw new IllegalArgumentException("startDate is required");
        }

        return periodRepository.create(DEMO_PATIENT_ID, startDate);
    }
}
