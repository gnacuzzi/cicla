package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.model.auth.UpdatePatientData;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;

public record UpdatePatientRequest(
        @NotBlank(message = "Debés completar el nombre.")
        @Size(max = ValidationLimits.PERSON_NAME_MAX_LENGTH,
                message = "El nombre no puede superar los 100 caracteres.")
        String firstName,
        @NotBlank(message = "Debés completar el apellido.")
        @Size(max = ValidationLimits.PERSON_NAME_MAX_LENGTH,
                message = "El apellido no puede superar los 100 caracteres.")
        String lastName,
        @NotNull(message = "Debés completar la fecha de nacimiento.")
        LocalDate birthDate) {
    public UpdatePatientData toData() { return new UpdatePatientData(firstName, lastName, birthDate); }
}
