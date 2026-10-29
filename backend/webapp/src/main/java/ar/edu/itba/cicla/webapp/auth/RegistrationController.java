package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.RegistrationService;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import jakarta.validation.Valid;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
public class RegistrationController {
    private final RegistrationService service;

    public RegistrationController(RegistrationService service) { this.service = service; }

    @PostMapping("/register")
    public ResponseEntity<PatientAccountResponse> register(@Valid @RequestBody RegisterRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED).body(PatientAccountResponse.from(service.register(request.toData())));
    }

    @ExceptionHandler(RegistrationException.class)
    public ResponseEntity<RegistrationError> handleRegistrationError(RegistrationException exception) {
        HttpStatus status = switch (exception.code()) {
            case "EMAIL_ALREADY_EXISTS" -> HttpStatus.CONFLICT;
            case "MAIL_SEND_FAILED", "MAIL_NOT_CONFIGURED" -> HttpStatus.SERVICE_UNAVAILABLE;
            default -> HttpStatus.BAD_REQUEST;
        };
        return ResponseEntity.status(status).body(new RegistrationError(exception.code(),
                exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<RegistrationError> handleInvalidBody() {
        return ResponseEntity.badRequest().body(new RegistrationError("INVALID_REQUEST",
                "Revisá los datos y el formato de la fecha (AAAA-MM-DD).", Map.of()));
    }

    public record RegistrationError(String code, String message, Map<String, String> fieldErrors) {}
}
