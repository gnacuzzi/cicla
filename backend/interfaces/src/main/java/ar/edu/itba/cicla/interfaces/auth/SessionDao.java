package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.AccountCredentials;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import java.time.Instant;
import java.util.Optional;
public interface SessionDao {
    Optional<AccountCredentials> findAccount(String email);
    void upgradeHash(long id, String previous, String upgraded);
    void create(String hash, long id, Instant now, Instant expiresAt);
    void revoke(String hash);
    Optional<PatientIdentity> findSession(String hash, Instant now);
}
