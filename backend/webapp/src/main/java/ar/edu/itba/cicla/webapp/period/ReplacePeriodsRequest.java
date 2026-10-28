package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.model.period.PeriodRange;
import java.time.LocalDate;
import java.util.List;

public record ReplacePeriodsRequest(List<PeriodRangeRequest> periods) {
    public List<PeriodRange> toRanges() {
        if (periods == null) throw new IllegalArgumentException("periods is required");
        return periods.stream().map(period -> {
            if (period == null) throw new IllegalArgumentException("period is required");
            return new PeriodRange(period.startDate(), period.endDate());
        }).toList();
    }

    public record PeriodRangeRequest(LocalDate startDate, LocalDate endDate) {}
}
