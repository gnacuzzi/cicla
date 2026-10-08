package ar.edu.itba.cicla.period;

import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonProperty;

public record PeriodResponse(long id, long patientId, String startDate, int durationDays) {
    @JsonProperty("endDate")
    public String endDate() {
        return LocalDate.parse(startDate).plusDays(durationDays - 1L).toString();
    }
}
