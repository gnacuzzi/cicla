package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.PasswordResetResult;

public interface PasswordResetService {
    /** Does not disclose whether the email belongs to an account. */
    void request(String email);
    PasswordResetResult inspect(String token);
    PasswordResetResult reset(String token, String password);
}
