package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.model.period.MenstrualPeriod;

public record PeriodResponse(long id, long patientId, String startDate, int durationDays, String endDate) {
    public static PeriodResponse from(MenstrualPeriod period) {
        return new PeriodResponse(period.id(), period.patientId(), period.startDate().toString(),
                period.durationDays(), period.endDate().toString());
    }
}
