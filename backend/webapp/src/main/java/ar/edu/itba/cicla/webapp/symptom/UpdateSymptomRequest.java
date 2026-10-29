package ar.edu.itba.cicla.webapp.symptom;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record UpdateSymptomRequest(
        @NotBlank(message = "El síntoma es obligatorio.")
        @Size(max = 100, message = "El síntoma no puede superar los 100 caracteres.")
        String symptom) {}
