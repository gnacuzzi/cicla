package ar.edu.itba.cicla.webapp.period;

import com.fasterxml.jackson.annotation.JsonIgnore;
import jakarta.validation.constraints.AssertTrue;
import java.time.LocalDate;

public record UpdatePeriodRequest(LocalDate startDate, LocalDate endDate) {
    @JsonIgnore
    @AssertTrue(message = "Debés enviar al menos una fecha.")
    public boolean isDateProvided() {
        return startDate != null || endDate != null;
    }
}
