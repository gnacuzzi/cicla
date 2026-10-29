package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetService;
import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.webapp.config.validation.NormalizedEmail;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
public class PasswordResetController {
    private final PasswordResetService service;

    public PasswordResetController(PasswordResetService service) { this.service = service; }

    @PostMapping("/forgot-password")
    public ResponseEntity<?> request(@Valid @RequestBody RecoveryRequest request) {
        service.request(request.email());
        return ResponseEntity.accepted().header("Cache-Control", "no-store").body(Map.of(
                "code", "PASSWORD_RESET_REQUESTED",
                "message", "Si el email corresponde a una cuenta, recibirás un enlace para cambiar tu contraseña."));
    }

    @GetMapping("/reset-password")
    public ResponseEntity<?> inspect(@RequestParam(defaultValue = "") String token) {
        return result(service.inspect(token));
    }

    @PostMapping("/reset-password")
    public ResponseEntity<?> reset(@Valid @RequestBody ResetRequest request) {
        return result(service.reset(request.token(), request.password()));
    }

    private ResponseEntity<?> result(PasswordResetResult result) {
        String code = switch (result) {
            case PENDING -> "PASSWORD_RESET_PENDING";
            case RESET -> "PASSWORD_RESET";
            case USED -> "RESET_TOKEN_USED";
            case EXPIRED -> "RESET_TOKEN_EXPIRED";
            case INVALID -> "INVALID_RESET_TOKEN";
        };
        String message = switch (result) {
            case PENDING -> "Ingresá tu nueva contraseña.";
            case RESET -> "Tu contraseña fue actualizada. Volvé a iniciar sesión en Cicla.";
            case USED -> "Este enlace ya se utilizó. Pedí uno nuevo si necesitás cambiar tu contraseña.";
            case EXPIRED -> "El enlace venció. Pedí un nuevo correo de recuperación.";
            case INVALID -> "El enlace no es válido. Abrí el último correo de Cicla o pedí otro.";
        };
        int status = switch (result) { case INVALID -> 400; case EXPIRED, USED -> 410; default -> 200; };
        return ResponseEntity.status(status).header("Cache-Control", "no-store")
                .header("Referrer-Policy", "no-referrer")
                .body(new RegistrationController.RegistrationError(code, message, Map.of()));
    }

    @ExceptionHandler(RegistrationException.class)
    public ResponseEntity<?> error(RegistrationException exception) {
        int status = switch (exception.code()) { case "MAIL_SEND_FAILED", "MAIL_NOT_CONFIGURED" -> 503; default -> 400; };
        return ResponseEntity.status(status).header("Cache-Control", "no-store").body(
                new RegistrationController.RegistrationError(exception.code(), exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<?> invalidBody() {
        return ResponseEntity.badRequest().header("Cache-Control", "no-store").body(
                new RegistrationController.RegistrationError("INVALID_REQUEST", "Revisá los datos del formulario.", Map.of()));
    }

    public record RecoveryRequest(
            @NotBlank(message = "Debés completar el email.")
            @Size(max = ValidationLimits.EMAIL_MAX_LENGTH,
                    message = "El email no puede superar los 254 caracteres.")
            @NormalizedEmail
            String email) {
        @Override public String toString() { return "RecoveryRequest[redacted]"; }
    }

    public record ResetRequest(
            @NotBlank(message = "El enlace de recuperación no es válido.") String token,
            @NotBlank(message = "Ingresá una contraseña.")
            @Size(min = ValidationLimits.PASSWORD_MIN_LENGTH,
                    message = "La contraseña debe tener al menos 8 caracteres.")
            @Size(max = ValidationLimits.PASSWORD_MAX_LENGTH,
                    message = "La contraseña no puede superar los 128 caracteres.")
            String password) {
        @Override public String toString() { return "ResetRequest[redacted]"; }
    }
}
