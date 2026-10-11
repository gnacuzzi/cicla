package ar.edu.itba.cicla.model.auth;

import java.time.OffsetDateTime;
public record VerificationAccount(long id, String firstName, boolean verified, OffsetDateTime sentAt) {}
