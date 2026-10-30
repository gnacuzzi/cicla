package ar.edu.itba.cicla.model.auth;

import java.util.Objects;

/** Correo preparado solo en memoria; nunca persistir, registrar ni devolver por HTTP. */
public record VerificationEmail(String email, String firstName, String link) {
    public VerificationEmail {
        Objects.requireNonNull(email);
        Objects.requireNonNull(firstName);
        Objects.requireNonNull(link);
    }

    @Override
    public String toString() { return "VerificationEmail[redacted]"; }
}
