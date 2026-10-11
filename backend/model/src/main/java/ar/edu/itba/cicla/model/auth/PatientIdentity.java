package ar.edu.itba.cicla.model.auth;

import java.time.Instant;
public record PatientIdentity(PatientAccount patient, Instant expiresAt) {}
