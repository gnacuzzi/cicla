package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.model.cycle.CycleSummary;

public record CycleSummaryResponse(String phase, String currentCycleStartDate,
                                   String currentPeriodEndDate, Integer currentCycleDay,
                                   Integer averageCycleDays, Integer lastCycleDays) {
    public static CycleSummaryResponse from(CycleSummary summary) {
        return new CycleSummaryResponse(summary.phase().name(),
                summary.currentCycleStartDate() == null ? null : summary.currentCycleStartDate().toString(),
                summary.currentPeriodEndDate() == null ? null : summary.currentPeriodEndDate().toString(),
                summary.currentCycleDay(), summary.averageCycleDays(), summary.lastCycleDays());
    }
}
