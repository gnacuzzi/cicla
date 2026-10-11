package ar.edu.itba.cicla.model.period;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
public record MenstrualPeriod(long id, long patientId, LocalDate startDate, int durationDays) {
    public LocalDate endDate() {
        return startDate.plusDays(durationDays - 1L);
    }

    public MenstrualPeriod endingOn(LocalDate endDate) {
        if (endDate == null || endDate.isBefore(startDate)) {
            throw new IllegalArgumentException("endDate must not precede startDate");
        }
        return new MenstrualPeriod(id, patientId, startDate,
                Math.toIntExact(ChronoUnit.DAYS.between(startDate, endDate) + 1));
    }
}
