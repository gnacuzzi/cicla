package ar.edu.itba.cicla.model.period;

import java.time.LocalDate;
public record MenstrualPeriod(long id, long patientId, LocalDate startDate, int durationDays) {
    public LocalDate endDate() {
        return startDate.plusDays(durationDays - 1L);
    }

    public PeriodRange range() {
        return new PeriodRange(startDate, endDate());
    }

    public MenstrualPeriod endingOn(LocalDate endDate) {
        var range = new PeriodRange(startDate, endDate);
        return new MenstrualPeriod(id, patientId, startDate, range.durationDays());
    }
}
