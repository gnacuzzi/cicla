package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.AccountCredentials;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import java.time.Instant;
import java.util.Optional;
public interface SessionDao {
    Optional<AccountCredentials> findAccount(String email);
    void upgradeHash(long id, String previous, String upgraded);
    /** Creates a session only if the password hash verified by the caller is still current. */
    boolean createIfCredentialsMatch(String hash, long id, String expectedPasswordHash,
                                     Instant now, Instant expiresAt);
    void revoke(String hash);
    Optional<PatientIdentity> findSession(String hash, Instant now);

    /** Deletes at most {@code limit} sessions expired at or before the cutoff. */
    int deleteExpiredBefore(Instant cutoff, int limit);
}
