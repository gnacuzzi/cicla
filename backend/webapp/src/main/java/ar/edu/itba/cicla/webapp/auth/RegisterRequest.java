package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationData;
import ar.edu.itba.cicla.webapp.config.validation.NormalizedEmail;
import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.OptBoolean;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record RegisterRequest(
                              @NotBlank(message = "Debés completar el nombre.")
                              @Size(max = 100, message = "El nombre no puede superar los 100 caracteres.")
                              String firstName,
                              @NotBlank(message = "Debés completar el apellido.")
                              @Size(max = 100, message = "El apellido no puede superar los 100 caracteres.")
                              String lastName,
                              @NotBlank(message = "Debés completar el email.")
                              @Size(max = 254, message = "El email es demasiado largo.")
                              @NormalizedEmail
                              String email,
                              @NotNull(message = "Debés completar la fecha de nacimiento.")
                              @JsonFormat(pattern = "uuuu-MM-dd", lenient = OptBoolean.FALSE)
                              LocalDate birthDate,
                              @NotBlank(message = "Debés completar la contraseña.")
                              @Size(min = 8, message = "La contraseña debe tener al menos 8 caracteres.")
                              @Size(max = 128, message = "La contraseña no puede superar los 128 caracteres.")
                              String password) {
    public RegistrationData toData() {
        return new RegistrationData(firstName, lastName, email, birthDate, password);
    }

    @Override
    public String toString() {
        return "RegisterRequest[redacted]";
    }
}
