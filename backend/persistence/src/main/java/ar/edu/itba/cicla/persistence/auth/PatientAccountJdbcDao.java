package ar.edu.itba.cicla.persistence.auth;

import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.model.auth.DuplicateEmailException;
import java.sql.Date;
import java.time.LocalDate;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class PatientAccountJdbcDao implements PatientAccountDao {
    private final JdbcTemplate jdbc;

    public PatientAccountJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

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
