package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.VerificationAccount;
import ar.edu.itba.cicla.model.auth.VerificationToken;
import java.time.Instant;
public interface VerificationDao {
    void save(long patientId, String hash, Instant createdAt, Instant expiresAt);
    VerificationAccount lockPendingAccount(String email);
    VerificationToken find(String hash, boolean lock);
    void consume(long patientId, Instant now);
}
