package ar.edu.itba.cicla.webapp.contraception;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record SelectContraceptiveRequest(
        @NotBlank(message = "Elegí un método anticonceptivo.")
        @Size(max = 40, message = "Elegí una opción válida de la lista.")
        String methodCode,
        @Size(max = ValidationLimits.CONTRACEPTIVE_METHOD_NAME_MAX_LENGTH,
                message = "El nombre no puede superar los 100 caracteres.")
        String methodName) {}
