package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.LoginResult;
import java.time.Instant;
public record LoginResponse(String accessToken, String tokenType, Instant expiresAt, PatientResponse patient) {
    public static LoginResponse from(LoginResult result) {
        return new LoginResponse(result.accessToken(), result.tokenType(), result.expiresAt(), PatientResponse.from(result.patient()));
    }
    @Override public String toString() { return "LoginResponse[redacted]"; }
}
