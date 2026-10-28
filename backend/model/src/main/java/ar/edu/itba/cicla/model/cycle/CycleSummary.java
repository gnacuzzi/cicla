package ar.edu.itba.cicla.model.cycle;

import java.time.LocalDate;
import java.util.Objects;

public record CycleSummary(CyclePhase phase, LocalDate currentCycleStartDate,
                           LocalDate currentPeriodEndDate, Integer currentCycleDay,
                           Integer averageCycleDays, Integer lastCycleDays) {
    public CycleSummary {
        Objects.requireNonNull(phase, "phase is required");
        boolean hasCurrentData = currentCycleStartDate != null
                || currentPeriodEndDate != null || currentCycleDay != null;
        if (phase == CyclePhase.NO_DATA && (hasCurrentData
                || averageCycleDays != null || lastCycleDays != null)) {
            throw new IllegalArgumentException("NO_DATA summary cannot have cycle data");
        }
        if (phase != CyclePhase.NO_DATA && (currentCycleStartDate == null
                || currentPeriodEndDate == null || currentCycleDay == null || currentCycleDay < 1)) {
            throw new IllegalArgumentException("current cycle data is required");
        }
        if (currentCycleStartDate != null && currentPeriodEndDate != null
                && currentPeriodEndDate.isBefore(currentCycleStartDate)) {
            throw new IllegalArgumentException("current period end must not precede its start");
        }
        if ((averageCycleDays == null) != (lastCycleDays == null)) {
            throw new IllegalArgumentException("cycle statistics must be provided together");
        }
        if ((averageCycleDays != null && averageCycleDays < 1)
                || (lastCycleDays != null && lastCycleDays < 1)) {
            throw new IllegalArgumentException("cycle statistics must be positive");
        }
    }
}
