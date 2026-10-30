package ar.edu.itba.cicla.webapp.validation;

import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.webapp.analysis.UpdateBloodAnalysisRequest;
import ar.edu.itba.cicla.webapp.auth.LoginRequest;
import ar.edu.itba.cicla.webapp.auth.RegisterRequest;
import ar.edu.itba.cicla.webapp.auth.UpdatePatientRequest;
import ar.edu.itba.cicla.webapp.contraception.SelectContraceptiveRequest;
import ar.edu.itba.cicla.webapp.period.CreatePeriodRequest;
import ar.edu.itba.cicla.webapp.period.ReplacePeriodsRequest;
import ar.edu.itba.cicla.webapp.period.UpdatePeriodRequest;
import ar.edu.itba.cicla.webapp.study.UpdateOtherStudyRequest;
import ar.edu.itba.cicla.webapp.symptom.CreateSymptomRequest;
import ar.edu.itba.cicla.webapp.symptom.UpdateSymptomRequest;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RequestDtoValidationTest {
    private final Validator validator = Validation.buildDefaultValidatorFactory().getValidator();

    @Test
    void validatesAuthenticationAndProfileRequestShape() {
        assertEquals(Map.of(
                "firstName", "Debés completar el nombre.",
                "lastName", "Debés completar el apellido.",
                "email", "Debés completar el email.",
                "birthDate", "Debés completar la fecha de nacimiento.",
                "password", "Debés completar la contraseña."),
                errors(new RegisterRequest(null, null, null, null, null)));

        assertEquals("Ingresá un email válido.",
                errors(new LoginRequest("sin-arroba", "secreto-seguro")).get("email"));
        assertEquals("Debés completar el nombre.",
                errors(new UpdatePatientRequest(" ", "Pérez", LocalDate.of(2000, 1, 1))).get("firstName"));
    }

    @Test
    void validatesContraceptivePeriodStudyAndSymptomRequests() {
        assertEquals("Elegí un método anticonceptivo.",
                errors(new SelectContraceptiveRequest(" ", null)).get("methodCode"));
        assertEquals("La fecha de inicio es obligatoria.",
                errors(new CreatePeriodRequest(null)).get("startDate"));
        assertEquals("La fecha de fin es obligatoria.", errors(new ReplacePeriodsRequest(List.of(
                new ReplacePeriodsRequest.PeriodRangeRequest(LocalDate.of(2026, 1, 1), null))))
                .get("periods[0].endDate"));
        assertEquals("Debés enviar al menos una fecha.",
                errors(new UpdatePeriodRequest(null, null)).get("dateProvided"));
        assertEquals("La categoría es obligatoria.",
                errors(new UpdateOtherStudyRequest("Ecografía", LocalDate.of(2026, 1, 1), null)).get("category"));
        assertEquals("El síntoma es obligatorio.",
                errors(new CreateSymptomRequest(LocalDate.of(2026, 1, 1), " ")).get("symptom"));
        assertEquals("El síntoma no puede superar los 100 caracteres.",
                errors(new UpdateSymptomRequest("a".repeat(101))).get("symptom"));
    }

    @Test
    void cascadesValidationIntoBloodResultsAndReferenceRanges() {
        var request = new UpdateBloodAnalysisRequest(0L, LocalDate.of(2026, 1, 1), List.of(
                new UpdateBloodAnalysisRequest.ResultRequest(-1L, "a".repeat(256), "92", null,
                        "mg/dl", new UpdateBloodAnalysisRequest.ReferenceRangeRequest(
                        "a".repeat(101), null, null), null)));

        Map<String, String> errors = errors(request);
        assertEquals("El id del resultado debe ser positivo.", errors.get("results[0].id"));
        assertEquals("El nombre del resultado no puede superar los 255 caracteres.",
                errors.get("results[0].originalName"));
        assertEquals("El mínimo de referencia no puede superar los 100 caracteres.",
                errors.get("results[0].referenceRange.minimum"));
    }

    @Test
    void leavesStateAndTimeDependentBusinessRulesToServices() {
        assertTrue(errors(new RegisterRequest("Ana", "Pérez", "ana@example.com",
                LocalDate.now().plusYears(1), "secreto-seguro")).isEmpty());
        assertTrue(errors(new SelectContraceptiveRequest("pill", null)).isEmpty());
        assertTrue(errors(new UpdateBloodAnalysisRequest(0L, null, List.of())).isEmpty());
        assertTrue(errors(new UpdateOtherStudyRequest("Ecografía", LocalDate.now().plusYears(1),
                StudyCategory.ULTRASOUND)).isEmpty());
    }

    @Test
    void requiresANonNegativeBloodAnalysisVersion() {
        assertEquals("La versión del análisis es obligatoria.",
                errors(new UpdateBloodAnalysisRequest(null, null, List.of())).get("version"));
        assertEquals("La versión del análisis no puede ser negativa.",
                errors(new UpdateBloodAnalysisRequest(-1L, null, List.of())).get("version"));
    }

    private Map<String, String> errors(Object request) {
        return validator.validate(request).stream().collect(Collectors.toMap(
                violation -> violation.getPropertyPath().toString(),
                ConstraintViolation::getMessage,
                (required, ignored) -> required));
    }
}
