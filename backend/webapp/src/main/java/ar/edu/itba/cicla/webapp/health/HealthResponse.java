package ar.edu.itba.cicla.webapp.health;

import ar.edu.itba.cicla.model.health.HealthReport;
import ar.edu.itba.cicla.model.health.HealthStatus;
import com.fasterxml.jackson.annotation.JsonIgnore;

public record HealthResponse(
        HealthStatus status,
        HealthStatus application,
        HealthStatus database
) {

    public static HealthResponse from(HealthReport report) {
        return new HealthResponse(report.status(), report.application(), report.database());
    }

    public static HealthResponse up() {
        return new HealthResponse(HealthStatus.UP, HealthStatus.UP, HealthStatus.UP);
    }

    public static HealthResponse databaseDown() {
        return new HealthResponse(HealthStatus.DOWN, HealthStatus.UP, HealthStatus.DOWN);
    }

    @JsonIgnore
    public boolean isUp() {
        return status == HealthStatus.UP;
    }
}
