package ar.edu.itba.cicla.webapp.config;

import ar.edu.itba.cicla.webapp.analysis.ApiError;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.validation.FieldError;
import org.springframework.validation.ObjectError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class RequestValidationExceptionHandler {

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ApiError> handle(MethodArgumentNotValidException exception) {
        Map<String, String> fieldErrors = new LinkedHashMap<>();
        exception.getBindingResult().getAllErrors().stream()
                .sorted(Comparator.comparingInt(RequestValidationExceptionHandler::priority))
                .forEach(error -> fieldErrors.putIfAbsent(field(error), message(error)));

        return ResponseEntity.badRequest().body(new ApiError(
                "VALIDATION_ERROR", "Revisá los datos del formulario.", fieldErrors));
    }

    private static int priority(ObjectError error) {
        return switch (error.getCode() == null ? "" : error.getCode()) {
            case "NotNull", "NotBlank", "NotEmpty" -> 0;
            case "Size" -> 1;
            case "Email", "NormalizedEmail", "Pattern", "Positive" -> 2;
            default -> 3;
        };
    }

    private static String field(ObjectError error) {
        return error instanceof FieldError fieldError ? fieldError.getField() : error.getObjectName();
    }

    private static String message(ObjectError error) {
        return error.getDefaultMessage() == null ? "El valor no es válido." : error.getDefaultMessage();
    }
}
