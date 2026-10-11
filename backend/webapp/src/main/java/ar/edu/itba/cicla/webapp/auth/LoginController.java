package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
public class LoginController {
    private final LoginService service;
    public LoginController(LoginService service) { this.service = service; }

    @PostMapping("/login")
    public LoginResponse login(@RequestBody LoginRequest request) { return LoginResponse.from(service.login(request.toCredentials())); }

    @GetMapping("/me")
    public SessionResponse me(Authentication authentication) { return SessionResponse.from((PatientIdentity) authentication.getPrincipal()); }

    @PostMapping("/logout")
    public ResponseEntity<Void> logout(@RequestHeader("Authorization") String authorization) {
        service.logout(authorization.substring(7));
        return ResponseEntity.noContent().build();
    }

    @ExceptionHandler(RegistrationException.class)
    public ResponseEntity<RegistrationController.RegistrationError> error(RegistrationException exception) {
        int status = switch (exception.code()) {
            case "INVALID_CREDENTIALS" -> 401;
            case "EMAIL_NOT_VERIFIED" -> 403;
            default -> 400;
        };
        return ResponseEntity.status(status).body(new RegistrationController.RegistrationError(
            exception.code(), exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<RegistrationController.RegistrationError> invalidBody() {
        return ResponseEntity.badRequest().body(new RegistrationController.RegistrationError(
            "INVALID_REQUEST", "Revisá los datos del formulario.", Map.of()));
    }
}
