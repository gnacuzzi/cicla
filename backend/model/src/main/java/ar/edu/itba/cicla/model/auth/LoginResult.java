package ar.edu.itba.cicla.model.auth;

import java.time.Instant;
public record LoginResult(String accessToken, String tokenType, Instant expiresAt, PatientAccount patient) {
    @Override public String toString() { return "LoginResult[redacted]"; }
}
