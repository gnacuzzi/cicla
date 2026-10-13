package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.PasswordResetAccount;
import ar.edu.itba.cicla.model.auth.PasswordResetToken;
import java.time.Instant;
import java.util.Optional;

public interface PasswordResetDao {
    /** Lock and save must run in the same transaction to serialize requests and enforce cooldown. */
    Optional<PasswordResetAccount> lockAccount(String email);

    /** Stores only the token digest; replaces the previous token and clears its consumed state. */
    void save(long patientId, String tokenHash, Instant createdAt, Instant expiresAt);

    Optional<PasswordResetToken> find(String tokenHash);

    /** Atomically consumes a valid token, updates the password hash and revokes all account sessions. */
    boolean resetPassword(String tokenHash, String passwordHash, Instant now);
}
