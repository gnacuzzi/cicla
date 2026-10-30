package ar.edu.itba.cicla.persistence.period;

import ar.edu.itba.cicla.interfaces.period.PeriodDao;
import ar.edu.itba.cicla.model.period.MenstrualPeriod;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.List;
import java.util.ArrayList;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Repository;
@Repository
public class PeriodJdbcDao implements PeriodDao {
    private final JdbcTemplate jdbc;
    public PeriodJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    @Override
    public void lockPatient(long patientId) {
        jdbc.queryForObject("SELECT id FROM patients WHERE id = ? FOR UPDATE", Long.class, patientId);
    }

    @Override
    public List<MenstrualPeriod> findByPatientId(long patientId) {
        return jdbc.query("SELECT id, patient_id, start_date, duration_days FROM menstrual_periods WHERE patient_id = ? ORDER BY start_date DESC, id DESC",
                this::map, patientId);
    }

    @Override
    public List<MenstrualPeriod> findRecentForHistory(long patientId, MedicalHistoryQuery query, int limit) {
        if (limit <= 0) throw new IllegalArgumentException("limit must be positive");
        String sql = "SELECT id, patient_id, start_date, duration_days FROM menstrual_periods WHERE patient_id = ?";
        var args = new ArrayList<Object>();
        args.add(patientId);
        if (query.from() != null) {
            // PostgreSQL date + integer keeps inclusive clinical dates without timezone conversion.
            sql += " AND start_date <= ? AND start_date + (duration_days - 1) >= ?";
            args.add(Date.valueOf(query.to()));
            args.add(Date.valueOf(query.from()));
        }
        sql += " ORDER BY start_date DESC, id DESC LIMIT ?";
        args.add(limit);
        return jdbc.query(sql, this::map, args.toArray());
    }

    @Override
    public Optional<MenstrualPeriod> findById(long patientId, long id) {
        return jdbc.query("SELECT id, patient_id, start_date, duration_days FROM menstrual_periods WHERE patient_id = ? AND id = ? FOR UPDATE",
                this::map, patientId, id).stream().findFirst();
    }

    @Override
    public MenstrualPeriod create(long patientId, LocalDate startDate, int durationDays) {
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO menstrual_periods (patient_id, start_date, duration_days) VALUES (?, ?, ?)", new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setDate(2, Date.valueOf(startDate));
            statement.setInt(3, durationDays);
            return statement;
        }, keyHolder);
        Number key = keyHolder.getKey();
        if (key == null) throw new IllegalStateException("Period id was not generated");
        return new MenstrualPeriod(key.longValue(), patientId, startDate, durationDays);
    }

    @Override
    public Optional<MenstrualPeriod> updateDuration(long patientId, long id, int durationDays) {
        return jdbc.query("UPDATE menstrual_periods SET duration_days = ? WHERE patient_id = ? AND id = ? RETURNING id, patient_id, start_date, duration_days",
                this::map, durationDays, patientId, id).stream().findFirst();
    }

    @Override
    public Optional<MenstrualPeriod> updateDates(long patientId, long id, LocalDate startDate, int durationDays) {
        return jdbc.query("UPDATE menstrual_periods SET start_date = ?, duration_days = ? WHERE patient_id = ? AND id = ? RETURNING id, patient_id, start_date, duration_days",
                this::map, Date.valueOf(startDate), durationDays, patientId, id).stream().findFirst();
    }

    @Override
    public boolean delete(long patientId, long id) {
        return jdbc.update("DELETE FROM menstrual_periods WHERE patient_id = ? AND id = ?", patientId, id) > 0;
    }

    private MenstrualPeriod map(ResultSet rs, int row) throws SQLException {
        return new MenstrualPeriod(rs.getLong("id"), rs.getLong("patient_id"),
                rs.getDate("start_date").toLocalDate(), rs.getInt("duration_days"));
    }
}
