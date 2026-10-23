package ar.edu.itba.cicla.persistence.contraception;

import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveDao;
import ar.edu.itba.cicla.model.contraception.ContraceptiveMethod;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class ContraceptiveJdbcDao implements ContraceptiveDao {
    private static final String SELECTION_QUERY = """
            SELECT h.id, h.patient_id, h.method_code, h.method_name, h.selected_at, h.ended_at,
                   m.display_name, m.display_order, m.active
            FROM patient_contraceptive_history h
            JOIN contraceptive_methods m ON m.code = h.method_code
            """;
    private final JdbcTemplate jdbc;

    public ContraceptiveJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public List<ContraceptiveMethod> findAllActiveMethods() {
        return jdbc.query("""
                SELECT code, display_name, display_order, active FROM contraceptive_methods
                WHERE active ORDER BY display_order, code
                """, this::mapMethod);
    }

    @Override
    public Optional<ContraceptiveMethod> findMethodByCode(String code) {
        return jdbc.query("""
                SELECT code, display_name, display_order, active FROM contraceptive_methods
                WHERE code = ?
                """, this::mapMethod, code).stream().findFirst();
    }

    @Override
    public Optional<ContraceptiveSelection> findCurrent(long patientId) {
        return jdbc.query(SELECTION_QUERY + " WHERE h.patient_id = ? AND h.ended_at IS NULL",
                this::mapSelection, patientId).stream().findFirst();
    }

    @Override
    public List<ContraceptiveSelection> findHistory(long patientId) {
        return jdbc.query(SELECTION_QUERY + " WHERE h.patient_id = ? ORDER BY h.selected_at DESC, h.id DESC",
                this::mapSelection, patientId);
    }

    @Override
    @Transactional
    public Optional<ContraceptiveSelection> replaceCurrent(long patientId, String methodCode, String methodName) {
        // Serializa también la primera selección, cuando todavía no hay una fila de historial.
        var patients = jdbc.queryForList("SELECT id FROM patients WHERE id = ? FOR UPDATE", Long.class, patientId);
        if (patients.isEmpty()) return Optional.empty();
        var methods = jdbc.query("""
                SELECT code, display_name, display_order, active FROM contraceptive_methods
                WHERE code = ? AND active FOR SHARE
                """, this::mapMethod, methodCode);
        if (methods.isEmpty()) return Optional.empty();
        var current = findCurrent(patientId);
        if (current.isPresent() && current.get().method().code().equals(methodCode)
                && Objects.equals(current.get().methodName(), methodName)) {
            return current;
        }
        // El instante se toma después del bloqueo: CURRENT_TIMESTAMP sería el inicio
        // de la transacción y podría preceder a una selección concurrente ya guardada.
        var selectedAt = jdbc.queryForObject("SELECT clock_timestamp()", OffsetDateTime.class);
        jdbc.update("""
                UPDATE patient_contraceptive_history SET ended_at = ?
                WHERE patient_id = ? AND ended_at IS NULL
                """, selectedAt, patientId);
        var saved = jdbc.query("""
                INSERT INTO patient_contraceptive_history (patient_id, method_code, method_name, selected_at)
                VALUES (?, ?, ?, ?)
                RETURNING id, patient_id, method_name, selected_at, ended_at
                """, (rs, row) -> mapSelection(rs, methods.getFirst()), patientId, methodCode, methodName, selectedAt);
        return Optional.of(saved.getFirst());
    }

    private ContraceptiveMethod mapMethod(ResultSet rs, int row) throws SQLException {
        return new ContraceptiveMethod(rs.getString("code"), rs.getString("display_name"),
                rs.getInt("display_order"), rs.getBoolean("active"));
    }

    private ContraceptiveSelection mapSelection(ResultSet rs, int row) throws SQLException {
        return mapSelection(rs, new ContraceptiveMethod(rs.getString("method_code"), rs.getString("display_name"),
                rs.getInt("display_order"), rs.getBoolean("active")));
    }

    private ContraceptiveSelection mapSelection(ResultSet rs, ContraceptiveMethod method) throws SQLException {
        var endedAt = rs.getObject("ended_at", OffsetDateTime.class);
        return new ContraceptiveSelection(rs.getLong("id"), rs.getLong("patient_id"), method,
                rs.getString("method_name"), rs.getObject("selected_at", OffsetDateTime.class).toInstant(),
                endedAt == null ? null : endedAt.toInstant());
    }
}
