package ar.edu.itba.cicla.model.auth;

import java.time.Instant;

public record PasswordResetToken(long patientId, Instant expiresAt, boolean used) {}
