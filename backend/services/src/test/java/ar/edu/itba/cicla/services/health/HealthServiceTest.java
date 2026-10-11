package ar.edu.itba.cicla.services.health;

import ar.edu.itba.cicla.model.health.HealthStatus;
import org.junit.jupiter.api.Test;
import static org.assertj.core.api.Assertions.assertThat;

class HealthServiceTest {
    @Test
    void returnsUpWhenMigratedDatabaseStatusResponds() {
        var response = new HealthServiceImpl(() -> true).check();
        assertThat(response.status()).isEqualTo(HealthStatus.UP);
        assertThat(response.application()).isEqualTo(HealthStatus.UP);
        assertThat(response.database()).isEqualTo(HealthStatus.UP);
    }

    @Test
    void returnsDownWhenDatabaseThrowsException() {
        var response = new HealthServiceImpl(() -> { throw new IllegalStateException("Database unavailable"); }).check();
        assertThat(response.status()).isEqualTo(HealthStatus.DOWN);
        assertThat(response.application()).isEqualTo(HealthStatus.UP);
        assertThat(response.database()).isEqualTo(HealthStatus.DOWN);
    }
}
