package ar.edu.itba.cicla.persistence.auth;

import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.model.auth.DuplicateEmailException;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import java.sql.Date;
import java.time.LocalDate;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class PatientAccountJdbcDao implements PatientAccountDao {
    private final JdbcTemplate jdbc;

    public PatientAccountJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    @Override
    public Optional<PatientAccount> updateProfile(long patientId, String firstName, String lastName, LocalDate birthDate) {
        return jdbc.query("""
                WITH updated AS (
                    UPDATE patients SET first_name = ?, last_name = ?, birth_date = ?
                    WHERE id = ? AND EXISTS (SELECT 1 FROM patient_accounts WHERE patient_id = patients.id)
                    RETURNING id, first_name, last_name, birth_date
                )
                SELECT p.*, a.email, a.email_verified_at
                FROM updated p JOIN patient_accounts a ON a.patient_id = p.id
                """, (rs, row) -> new PatientAccount(rs.getLong("id"), rs.getString("first_name"),
                rs.getString("last_name"), rs.getString("email"), rs.getObject("birth_date", LocalDate.class),
                rs.getTimestamp("email_verified_at") == null ? "PENDING_VERIFICATION" : "VERIFIED"),
                firstName, lastName, Date.valueOf(birthDate), patientId).stream().findFirst();
    }

    @Override
    public Optional<LocalDate> findBirthDateByPatientId(long patientId) {
        return jdbc.query("SELECT birth_date FROM patients WHERE id = ?",
                rs -> rs.next()
                        ? Optional.ofNullable(rs.getObject("birth_date", LocalDate.class))
                        : Optional.empty(),
                patientId);
    }

    public long create(String firstName, String lastName, LocalDate birthDate,
                       String email, String passwordHash) {
        Long id = jdbc.queryForObject(
                "INSERT INTO patients (first_name, last_name, birth_date) VALUES (?, ?, ?) RETURNING id",
                Long.class, firstName, lastName, Date.valueOf(birthDate));
        if (id == null) throw new IllegalStateException("Patient id was not generated");
        int inserted = jdbc.update("INSERT INTO patient_accounts (patient_id, email, password_hash) VALUES (?, ?, ?) ON CONFLICT (email) DO NOTHING",
                id, email, passwordHash);
        if (inserted == 0) {
            throw new DuplicateEmailException();
        }
        return id;
    }
}
