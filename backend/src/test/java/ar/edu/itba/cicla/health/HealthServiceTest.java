package ar.edu.itba.cicla.health;

import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

import static org.assertj.core.api.Assertions.assertThat;

class HealthServiceTest {

    @Test
    void returnsUpWhenDatabaseResponds() {
        HealthService healthService = new HealthService(new QueryResultJdbcTemplate(1));

        HealthResponse response = healthService.check();

        assertThat(response.status()).isEqualTo(HealthStatus.UP);
        assertThat(response.application()).isEqualTo(HealthStatus.UP);
        assertThat(response.database()).isEqualTo(HealthStatus.UP);
    }

    @Test
    void returnsDownWhenDatabaseThrowsException() {
        HealthService healthService = new HealthService(new FailingJdbcTemplate());

        HealthResponse response = healthService.check();

        assertThat(response.status()).isEqualTo(HealthStatus.DOWN);
        assertThat(response.application()).isEqualTo(HealthStatus.UP);
        assertThat(response.database()).isEqualTo(HealthStatus.DOWN);
    }

    private static class QueryResultJdbcTemplate extends JdbcTemplate {
        private final Integer result;

        private QueryResultJdbcTemplate(Integer result) {
            this.result = result;
        }

        @Override
        public <T> T queryForObject(String sql, Class<T> requiredType) {
            return requiredType.cast(result);
        }
    }

    private static class FailingJdbcTemplate extends JdbcTemplate {
        @Override
        public <T> T queryForObject(String sql, Class<T> requiredType) {
            throw new IllegalStateException("Database unavailable");
        }
    }
}
