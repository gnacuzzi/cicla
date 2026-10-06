package ar.edu.itba.cicla.health;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@Service
public class HealthService {

    private static final Logger LOGGER = LoggerFactory.getLogger(HealthService.class);

    private final JdbcTemplate jdbcTemplate;

    public HealthService(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public HealthResponse check() {
        try {
            Integer result = jdbcTemplate.queryForObject(
                    "SELECT id FROM database_status WHERE id = 1",
                    Integer.class
            );
            return Integer.valueOf(1).equals(result) ? HealthResponse.up() : HealthResponse.databaseDown();
        } catch (RuntimeException exception) {
            Throwable rootCause = rootCause(exception);
            LOGGER.warn("Database health check failed: {}", rootCause.getMessage());
            return HealthResponse.databaseDown();
        }
    }

    private Throwable rootCause(Throwable throwable) {
        Throwable current = throwable;
        while (current.getCause() != null && current.getCause() != current) {
            current = current.getCause();
        }
        return current;
    }
}
