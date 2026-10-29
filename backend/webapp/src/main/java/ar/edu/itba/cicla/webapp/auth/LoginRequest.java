package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.webapp.config.validation.NormalizedEmail;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record LoginRequest(
        @NotBlank(message = "Debés completar el email.")
        @Size(max = ValidationLimits.EMAIL_MAX_LENGTH, message = "El email es demasiado largo.")
        @NormalizedEmail
        String email,
        @NotBlank(message = "Debés completar la contraseña.")
        @Size(max = ValidationLimits.PASSWORD_MAX_LENGTH,
                message = "La contraseña no puede superar los 128 caracteres.")
        String password) {
    public LoginCredentials toCredentials() { return new LoginCredentials(email, password); }
    @Override public String toString() { return "LoginRequest[redacted]"; }
}
