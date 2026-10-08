package ar.edu.itba.cicla.period;

import java.sql.Date;
import java.sql.PreparedStatement;
import java.time.LocalDate;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class PeriodRepository {

    private final JdbcTemplate jdbcTemplate;

    public PeriodRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public PeriodResponse create(long patientId, LocalDate startDate) {
        KeyHolder keyHolder = new GeneratedKeyHolder();

        jdbcTemplate.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO menstrual_periods (patient_id, start_date) VALUES (?, ?)",
                    new String[]{"id"}
            );
            statement.setLong(1, patientId);
            statement.setDate(2, Date.valueOf(startDate));
            return statement;
        }, keyHolder);

        Number key = keyHolder.getKey();
        if (key == null) {
            throw new IllegalStateException("Period id was not generated");
        }

        return new PeriodResponse(key.longValue(), patientId, startDate.toString());
    }
}
