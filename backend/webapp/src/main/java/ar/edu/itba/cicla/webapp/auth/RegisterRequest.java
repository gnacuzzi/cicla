package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationData;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.webapp.config.validation.NormalizedEmail;
import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.OptBoolean;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record RegisterRequest(
                              @NotBlank(message = "Debés completar el nombre.")
                              @Size(max = ValidationLimits.PERSON_NAME_MAX_LENGTH,
                                      message = "El nombre no puede superar los 100 caracteres.")
                              String firstName,
                              @NotBlank(message = "Debés completar el apellido.")
                              @Size(max = ValidationLimits.PERSON_NAME_MAX_LENGTH,
                                      message = "El apellido no puede superar los 100 caracteres.")
                              String lastName,
                              @NotBlank(message = "Debés completar el email.")
                              @Size(max = ValidationLimits.EMAIL_MAX_LENGTH, message = "El email es demasiado largo.")
                              @NormalizedEmail
                              String email,
                              @NotNull(message = "Debés completar la fecha de nacimiento.")
                              @JsonFormat(pattern = "uuuu-MM-dd", lenient = OptBoolean.FALSE)
                              LocalDate birthDate,
                              @NotBlank(message = "Debés completar la contraseña.")
                              @Size(min = ValidationLimits.PASSWORD_MIN_LENGTH,
                                      message = "La contraseña debe tener al menos 8 caracteres.")
                              @Size(max = ValidationLimits.PASSWORD_MAX_LENGTH,
                                      message = "La contraseña no puede superar los 128 caracteres.")
                              String password) {
    public RegistrationData toData() {
        return new RegistrationData(firstName, lastName, email, birthDate, password);
    }

    @Override
    public String toString() {
        return "RegisterRequest[redacted]";
    }
}
