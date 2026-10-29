package ar.edu.itba.cicla.webapp.symptom;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;

public record CreateSymptomRequest(
        @NotNull(message = "La fecha es obligatoria.") LocalDate date,
        @NotBlank(message = "El síntoma es obligatorio.")
        @Size(max = ValidationLimits.SYMPTOM_MAX_LENGTH,
                message = "El síntoma no puede superar los 100 caracteres.")
        String symptom) {
}
