package ar.edu.itba.cicla.model.period;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;

/** Inclusive date range occupied by one menstrual period. */
public record PeriodRange(LocalDate startDate, LocalDate endDate) {
    public PeriodRange {
        if (startDate == null) throw new IllegalArgumentException("startDate is required");
        if (endDate == null) throw new IllegalArgumentException("endDate is required");
        if (endDate.isBefore(startDate)) {
            throw new IllegalArgumentException("endDate must not precede startDate");
        }
    }

    public int durationDays() {
        return Math.toIntExact(ChronoUnit.DAYS.between(startDate, endDate) + 1);
    }

    public boolean overlaps(PeriodRange other) {
        return !endDate.isBefore(other.startDate) && !startDate.isAfter(other.endDate);
    }
}
