package ar.edu.itba.cicla.persistence.auth;

import ar.edu.itba.cicla.interfaces.auth.VerificationDao;
import ar.edu.itba.cicla.model.auth.VerificationAccount;
import ar.edu.itba.cicla.model.auth.VerificationToken;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class VerificationJdbcDao implements VerificationDao {
    private final JdbcTemplate jdbc;
    public VerificationJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public void save(long patientId, String hash, Instant createdAt, Instant expiresAt) {
        jdbc.update("""
                INSERT INTO patient_email_verifications (patient_id, token_hash, created_at, expires_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT (patient_id) DO UPDATE SET token_hash = EXCLUDED.token_hash,
                    created_at = EXCLUDED.created_at, expires_at = EXCLUDED.expires_at, consumed_at = NULL
                """, patientId, hash, createdAt.atOffset(ZoneOffset.UTC), expiresAt.atOffset(ZoneOffset.UTC));
    }

    public VerificationAccount lockPendingAccount(String email) {
        var ids = jdbc.queryForList("SELECT patient_id FROM patient_accounts WHERE email = ? FOR UPDATE",
                Long.class, email);
        if (ids.isEmpty()) return null;
        // Read the cooldown in a fresh statement after acquiring the lock. A concurrent
        // resend may have committed a new timestamp while this transaction waited.
        var accounts = jdbc.query("""
                SELECT a.patient_id, p.first_name, a.email_verified_at,
                    (SELECT created_at FROM patient_email_verifications v WHERE v.patient_id = a.patient_id) AS sent_at
                FROM patient_accounts a JOIN patients p ON p.id = a.patient_id
                WHERE a.patient_id = ?
                """, (rs, row) -> new VerificationAccount(rs.getLong("patient_id"), rs.getString("first_name"),
                        rs.getObject("email_verified_at") != null,
                        rs.getObject("sent_at", OffsetDateTime.class)), ids.getFirst());
        return accounts.isEmpty() ? null : accounts.getFirst();
    }

    public VerificationToken find(String hash, boolean lock) {
        if (lock) {
            // Resend and consumption always lock the account first to serialize both operations.
            jdbc.queryForList("""
                    SELECT patient_id FROM patient_accounts
                    WHERE patient_id = (SELECT patient_id FROM patient_email_verifications WHERE token_hash = ?)
                    FOR UPDATE
                    """, hash);
        }
        var tokens = jdbc.query("""
                SELECT v.patient_id, v.expires_at, v.consumed_at, a.email_verified_at
                FROM patient_email_verifications v JOIN patient_accounts a ON a.patient_id = v.patient_id
                WHERE v.token_hash = ?
                """, (rs, row) -> new VerificationToken(rs.getLong("patient_id"),
                        rs.getObject("expires_at", OffsetDateTime.class).toInstant(),
                        rs.getObject("consumed_at") != null || rs.getObject("email_verified_at") != null), hash);
        return tokens.isEmpty() ? null : tokens.getFirst();
    }

    public void consume(long patientId, Instant now) {
        var timestamp = now.atOffset(ZoneOffset.UTC);
        jdbc.update("UPDATE patient_email_verifications SET consumed_at = ? WHERE patient_id = ?", timestamp, patientId);
        jdbc.update("UPDATE patient_accounts SET email_verified_at = ? WHERE patient_id = ?", timestamp, patientId);
    }

}
