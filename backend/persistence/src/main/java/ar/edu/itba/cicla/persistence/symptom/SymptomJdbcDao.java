package ar.edu.itba.cicla.persistence.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class SymptomJdbcDao implements SymptomDao {
    private final JdbcTemplate jdbcTemplate;

    public SymptomJdbcDao(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    @Override
    public void lockPatient(long patientId) {
        jdbcTemplate.queryForObject("SELECT id FROM patients WHERE id = ? FOR UPDATE", Long.class, patientId);
    }

    @Override
    public Optional<SymptomRecord> findById(long patientId, long id) {
        return jdbcTemplate.query("SELECT id, patient_id, symptom_date, symptom FROM symptoms WHERE patient_id = ? AND id = ?",
                this::map, patientId, id).stream().findFirst();
    }

    @Override
    public List<SymptomRecord> findByPatientId(long patientId, LocalDate date) {
        String query = "SELECT id, patient_id, symptom_date, symptom FROM symptoms WHERE patient_id = ?";
        Object[] args = date == null ? new Object[]{patientId} : new Object[]{patientId, Date.valueOf(date)};
        if (date != null) query += " AND symptom_date = ?";
        return jdbcTemplate.query(query + " ORDER BY symptom_date DESC, id DESC", this::map, args);
    }

    @Override
    public List<SymptomRecord> findInRange(long patientId, LocalDate startDate, LocalDate endDate) {
        return jdbcTemplate.query("""
                SELECT id, patient_id, symptom_date, symptom FROM symptoms
                WHERE patient_id = ? AND symptom_date >= ? AND symptom_date <= ?
                ORDER BY symptom_date DESC, id DESC
                """, this::map, patientId, Date.valueOf(startDate), Date.valueOf(endDate));
    }

    @Override
    public List<SymptomRecord> findForPeriods(long patientId, List<Long> periodIds) {
        if (periodIds.isEmpty()) return List.of();
        return new NamedParameterJdbcTemplate(jdbcTemplate).query("""
                WITH selected_periods AS (
                    SELECT p.start_date, p.start_date + (p.duration_days - 1) AS end_date
                    FROM menstrual_periods p
                    WHERE p.patient_id = :patientId AND p.id IN (:periodIds)
                )
                SELECT s.id, s.patient_id, s.symptom_date, s.symptom
                FROM symptoms s
                WHERE s.patient_id = :patientId
                  AND s.symptom_date >= (SELECT min(start_date) FROM selected_periods)
                  AND s.symptom_date <= (SELECT max(end_date) FROM selected_periods)
                  AND EXISTS (
                    SELECT 1 FROM selected_periods p
                    WHERE s.symptom_date >= p.start_date AND s.symptom_date <= p.end_date
                )
                ORDER BY s.symptom_date DESC, s.id DESC
                """, Map.of("patientId", patientId, "periodIds", periodIds), this::map);
    }

    @Override
    public SymptomRecord create(long patientId, LocalDate date, String symptom) {
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbcTemplate.update(connection -> {
            PreparedStatement statement = connection.prepareStatement(
                    "INSERT INTO symptoms (patient_id, symptom_date, symptom) VALUES (?, ?, ?)", new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setDate(2, Date.valueOf(date));
            statement.setString(3, symptom);
            return statement;
        }, keyHolder);
        Number key = keyHolder.getKey();
        if (key == null) throw new IllegalStateException("Symptom id was not generated");
        return new SymptomRecord(key.longValue(), patientId, date, symptom);
    }

    @Override
    public Optional<SymptomRecord> update(long patientId, long id, String symptom) {
        return jdbcTemplate.query("""
                UPDATE symptoms SET symptom = ? WHERE patient_id = ? AND id = ?
                RETURNING id, patient_id, symptom_date, symptom
                """, this::map, symptom, patientId, id).stream().findFirst();
    }

    @Override
    public boolean delete(long patientId, long id) {
        return jdbcTemplate.update("DELETE FROM symptoms WHERE patient_id = ? AND id = ?", patientId, id) > 0;
    }

    private SymptomRecord map(ResultSet rs, int row) throws SQLException {
        return new SymptomRecord(rs.getLong("id"), rs.getLong("patient_id"),
                rs.getDate("symptom_date").toLocalDate(), rs.getString("symptom"));
    }
}
