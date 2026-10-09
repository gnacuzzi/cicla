package ar.edu.itba.cicla.period;

import java.sql.Date;
import java.sql.PreparedStatement;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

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

    public List<PeriodResponse> findByPatientId(long patientId) {
        return jdbcTemplate.query(
                "SELECT id, patient_id, start_date, duration_days FROM menstrual_periods WHERE patient_id = ? ORDER BY start_date DESC, id DESC",
                (rs, rowNum) -> new PeriodResponse(rs.getLong("id"), rs.getLong("patient_id"), rs.getDate("start_date").toLocalDate().toString(), rs.getInt("duration_days")),
                patientId
        );
    }

    public PeriodResponse create(long patientId, LocalDate startDate, int durationDays) {
        KeyHolder keyHolder = new GeneratedKeyHolder();

        jdbcTemplate.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO menstrual_periods (patient_id, start_date, duration_days) VALUES (?, ?, ?)",
                    new String[]{"id"}
            );
            statement.setLong(1, patientId);
            statement.setDate(2, Date.valueOf(startDate));
            statement.setInt(3, durationDays);
            return statement;
        }, keyHolder);

        Number key = keyHolder.getKey();
        if (key == null) {
            throw new IllegalStateException("Period id was not generated");
        }

        return new PeriodResponse(key.longValue(), patientId, startDate.toString(), durationDays);
    }

    public Optional<PeriodResponse> updateEnd(long patientId, long id, LocalDate endDate) {
        List<PeriodResponse> updated = jdbcTemplate.query(
                "UPDATE menstrual_periods SET duration_days = (CAST(? AS date) - start_date) + 1 "
                        + "WHERE patient_id = ? AND id = ? AND start_date <= ? "
                        + "RETURNING id, patient_id, start_date, duration_days",
                (rs, rowNum) -> new PeriodResponse(rs.getLong("id"), rs.getLong("patient_id"),
                        rs.getDate("start_date").toLocalDate().toString(), rs.getInt("duration_days")),
                Date.valueOf(endDate), patientId, id, Date.valueOf(endDate));
        if (!updated.isEmpty()) return Optional.of(updated.getFirst());
        Integer count = jdbcTemplate.queryForObject(
                "SELECT COUNT(*) FROM menstrual_periods WHERE patient_id = ? AND id = ?",
                Integer.class, patientId, id);
        if (count != null && count > 0) {
            throw new IllegalArgumentException("endDate must not precede startDate");
        }
        return Optional.empty();
    }
}
