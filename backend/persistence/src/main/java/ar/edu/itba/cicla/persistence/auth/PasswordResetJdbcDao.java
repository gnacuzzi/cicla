package ar.edu.itba.cicla.persistence.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordResetDao;
import ar.edu.itba.cicla.model.auth.PasswordResetAccount;
import ar.edu.itba.cicla.model.auth.PasswordResetToken;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class PasswordResetJdbcDao implements PasswordResetDao {
    private final JdbcTemplate jdbc;

    public PasswordResetJdbcDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    @Override
    public Optional<PasswordResetAccount> lockAccount(String email) {
        var ids = jdbc.queryForList("SELECT patient_id FROM patient_accounts WHERE email = ? FOR UPDATE",
                Long.class, email);
        if (ids.isEmpty()) return Optional.empty();
        // Read the latest send timestamp after acquiring the account lock.
        return jdbc.query("""
                SELECT a.patient_id, p.first_name, a.email_verified_at, r.created_at
                FROM patient_accounts a JOIN patients p ON p.id = a.patient_id
                LEFT JOIN patient_password_resets r ON r.patient_id = a.patient_id
                WHERE a.patient_id = ?
                """, (rs, row) -> {
                    var sentAt = rs.getObject("created_at", OffsetDateTime.class);
                    return new PasswordResetAccount(rs.getLong("patient_id"), rs.getString("first_name"),
                            rs.getObject("email_verified_at") != null, sentAt == null ? null : sentAt.toInstant());
                }, ids.getFirst()).stream().findFirst();
    }

    @Override
    public void save(long patientId, String tokenHash, Instant createdAt, Instant expiresAt) {
        jdbc.update("""
                INSERT INTO patient_password_resets (patient_id, token_hash, created_at, expires_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT (patient_id) DO UPDATE SET token_hash = EXCLUDED.token_hash,
                    created_at = EXCLUDED.created_at, expires_at = EXCLUDED.expires_at, consumed_at = NULL
                """, patientId, tokenHash, createdAt.atOffset(ZoneOffset.UTC), expiresAt.atOffset(ZoneOffset.UTC));
    }

    @Override
    public Optional<PasswordResetToken> find(String tokenHash) {
        return jdbc.query("""
                SELECT patient_id, expires_at, consumed_at
                FROM patient_password_resets WHERE token_hash = ?
                """, (rs, row) -> new PasswordResetToken(rs.getLong("patient_id"),
                        rs.getObject("expires_at", OffsetDateTime.class).toInstant(),
                        rs.getObject("consumed_at") != null), tokenHash).stream().findFirst();
    }

    @Override
    @Transactional
    public boolean resetPassword(String tokenHash, String passwordHash, Instant now) {
        // Use the same account-first lock order as issuance. The following statement
        // sees any token replacement committed while this transaction waited.
        jdbc.queryForList("""
                SELECT patient_id FROM patient_accounts
                WHERE patient_id = (SELECT patient_id FROM patient_password_resets WHERE token_hash = ?)
                FOR UPDATE
                """, Long.class, tokenHash);
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                WITH consumed AS (
                    UPDATE patient_password_resets SET consumed_at = ?
                    WHERE token_hash = ? AND consumed_at IS NULL AND expires_at > ?
                    RETURNING patient_id
                ), updated AS (
                    UPDATE patient_accounts SET password_hash = ?
                    WHERE patient_id IN (SELECT patient_id FROM consumed)
                    RETURNING patient_id
                ), revoked AS (
                    DELETE FROM patient_sessions WHERE patient_id IN (SELECT patient_id FROM updated)
                )
                SELECT EXISTS (SELECT 1 FROM updated)
                """, Boolean.class, now.atOffset(ZoneOffset.UTC), tokenHash,
                now.atOffset(ZoneOffset.UTC), passwordHash));
    }
}
