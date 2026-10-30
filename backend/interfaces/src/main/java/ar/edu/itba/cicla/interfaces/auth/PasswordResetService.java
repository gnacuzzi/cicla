package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.PasswordResetResult;

public interface PasswordResetService {
    /**
     * Reserves a token and 60-second cooldown before attempting delivery outside the transaction.
     * Does not disclose account existence or SMTP failure. A committed replacement invalidates
     * the prior token even when delivery fails; a later request can recover after the cooldown.
     */
    void request(String email);
    PasswordResetResult inspect(String token);
    PasswordResetResult reset(String token, String password);
}
