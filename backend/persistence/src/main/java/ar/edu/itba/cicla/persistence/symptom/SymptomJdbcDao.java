package ar.edu.itba.cicla.persistence.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.time.LocalDate;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Repository;

@Repository
public class SymptomJdbcDao implements SymptomDao {
    private final JdbcTemplate jdbcTemplate;

    public SymptomJdbcDao(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public List<SymptomRecord> findByPatientId(long patientId, LocalDate date) {
        String query = "SELECT id, patient_id, symptom_date, symptom FROM symptoms WHERE patient_id = ?";
        Object[] args = date == null ? new Object[]{patientId} : new Object[]{patientId, Date.valueOf(date)};
        if (date != null) query += " AND symptom_date = ?";
        return jdbcTemplate.query(query + " ORDER BY symptom_date DESC, id DESC",
                (rs, rowNum) -> new SymptomRecord(rs.getLong("id"), rs.getLong("patient_id"),
                        rs.getDate("symptom_date").toLocalDate(), rs.getString("symptom")), args);
    }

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
}
