package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.model.period.PeriodRange;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import java.time.LocalDate;
import java.util.List;

public record ReplacePeriodsRequest(
        @NotNull(message = "La lista de períodos es obligatoria.")
        List<@NotNull(message = "El período es obligatorio.") @Valid PeriodRangeRequest> periods) {
    public List<PeriodRange> toRanges() {
        return periods.stream()
                .map(period -> new PeriodRange(period.startDate(), period.endDate()))
                .toList();
    }

    public record PeriodRangeRequest(
            @NotNull(message = "La fecha de inicio es obligatoria.") LocalDate startDate,
            @NotNull(message = "La fecha de fin es obligatoria.") LocalDate endDate) {}
}
