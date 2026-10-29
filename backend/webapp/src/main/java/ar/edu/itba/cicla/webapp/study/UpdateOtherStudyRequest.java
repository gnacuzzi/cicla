package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.model.study.StudyCategory;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;

public record UpdateOtherStudyRequest(
        @NotBlank(message = "El nombre del estudio es obligatorio.")
        @Size(max = ValidationLimits.STUDY_NAME_MAX_LENGTH,
                message = "El nombre no puede superar los 255 caracteres.")
        String name,
        @NotNull(message = "La fecha del estudio es obligatoria.") LocalDate studyDate,
        @NotNull(message = "La categoría es obligatoria.") StudyCategory category) {}
