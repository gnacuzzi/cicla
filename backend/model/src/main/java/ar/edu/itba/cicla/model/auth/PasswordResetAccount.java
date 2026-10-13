package ar.edu.itba.cicla.model.auth;

import java.time.Instant;

public record PasswordResetAccount(long patientId, String firstName, boolean verified, Instant sentAt) {}
