package ar.edu.itba.cicla.model.auth;

import java.time.Instant;
public record VerificationToken(long patientId, Instant expiresAt, boolean used) {}
