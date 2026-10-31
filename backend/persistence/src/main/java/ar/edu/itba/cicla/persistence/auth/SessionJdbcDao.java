package ar.edu.itba.cicla.persistence.auth;

import ar.edu.itba.cicla.interfaces.auth.SessionDao;
import ar.edu.itba.cicla.model.auth.AccountCredentials;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class SessionJdbcDao implements SessionDao {
    private final JdbcTemplate jdbc;
    public SessionJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public Optional<AccountCredentials> findAccount(String email) {
        return jdbc.query("""
            SELECT p.id, p.first_name, p.last_name, p.birth_date, a.email,
                   a.password_hash, a.email_verified_at
            FROM patient_accounts a JOIN patients p ON p.id = a.patient_id WHERE a.email = ?
            """, (rs, row) -> new AccountCredentials(new PatientAccount(rs.getLong("id"),
                rs.getString("first_name"), rs.getString("last_name"), rs.getString("email"),
                rs.getObject("birth_date", java.time.LocalDate.class),
                rs.getTimestamp("email_verified_at") == null ? "PENDING_VERIFICATION" : "VERIFIED"),
                rs.getString("password_hash")), email).stream().findFirst();
    }

    public void upgradeHash(long id, String previous, String upgraded) {
        jdbc.update("UPDATE patient_accounts SET password_hash = ? WHERE patient_id = ? AND password_hash = ?",
                upgraded, id, previous);
    }

    public boolean createIfCredentialsMatch(String hash, long id, String expectedPasswordHash,
                                            Instant now, Instant expiresAt) {
        return jdbc.update("""
                WITH account AS (
                    SELECT patient_id FROM patient_accounts
                    WHERE patient_id = ? AND password_hash = ?
                    FOR UPDATE
                )
                INSERT INTO patient_sessions (token_hash, patient_id, created_at, expires_at)
                SELECT ?, patient_id, ?, ? FROM account
                """, id, expectedPasswordHash, hash, Timestamp.from(now), Timestamp.from(expiresAt)) == 1;
    }

    public void revoke(String hash) {
        jdbc.update("DELETE FROM patient_sessions WHERE token_hash = ?", hash);
    }

    public Optional<PatientIdentity> findSession(String hash, Instant now) {
        return jdbc.query("""
            SELECT p.id, p.first_name, p.last_name, p.birth_date, a.email, s.expires_at
            FROM patient_sessions s JOIN patient_accounts a ON a.patient_id = s.patient_id
            JOIN patients p ON p.id = a.patient_id
            WHERE s.token_hash = ? AND s.expires_at > ? AND a.email_verified_at IS NOT NULL
            """, (rs, row) -> new PatientIdentity(new PatientAccount(rs.getLong("id"),
                rs.getString("first_name"), rs.getString("last_name"), rs.getString("email"),
                rs.getObject("birth_date", java.time.LocalDate.class), "VERIFIED"),
                rs.getTimestamp("expires_at").toInstant()), hash, Timestamp.from(now)).stream().findFirst();
    }

    public int deleteExpiredBefore(Instant cutoff, int limit) {
        if (limit <= 0) throw new IllegalArgumentException("limit must be positive");
        return jdbc.update("""
                DELETE FROM patient_sessions
                WHERE token_hash IN (
                    SELECT token_hash
                    FROM patient_sessions
                    WHERE expires_at <= ?
                    ORDER BY expires_at, token_hash
                    LIMIT ?
                    FOR UPDATE SKIP LOCKED
                )
                """, Timestamp.from(cutoff), limit);
    }

}
