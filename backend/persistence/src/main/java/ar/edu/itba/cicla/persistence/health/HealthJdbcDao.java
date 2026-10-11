package ar.edu.itba.cicla.persistence.health;

import ar.edu.itba.cicla.interfaces.health.HealthDao;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
@Repository
public class HealthJdbcDao implements HealthDao {
    private final JdbcTemplate jdbc;
    public HealthJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }
    @Override public boolean isAvailable() {
        return Integer.valueOf(1).equals(jdbc.queryForObject("SELECT id FROM database_status WHERE id = 1", Integer.class));
    }
}
