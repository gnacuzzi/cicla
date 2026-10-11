package ar.edu.itba.cicla.model.health;


public record HealthReport(HealthStatus status, HealthStatus application, HealthStatus database) {
    public static HealthReport up() { return new HealthReport(HealthStatus.UP, HealthStatus.UP, HealthStatus.UP); }
    public static HealthReport databaseDown() { return new HealthReport(HealthStatus.DOWN, HealthStatus.UP, HealthStatus.DOWN); }
    public boolean isUp() { return status == HealthStatus.UP; }
}
