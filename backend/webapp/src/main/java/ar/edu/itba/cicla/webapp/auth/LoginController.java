package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.PatientAccountService;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import jakarta.validation.Valid;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
public class LoginController {
    private final LoginService service;
    private final PatientAccountService patientService;

    public LoginController(LoginService service, PatientAccountService patientService) {
        this.service = service;
        this.patientService = patientService;
    }

    @PostMapping("/login")
    public LoginResponse login(@Valid @RequestBody LoginRequest request) {
        var result = service.login(request.toCredentials());
        return LoginResponse.from(result, patientService.findAgeByPatientId(result.patient().id()).orElse(null));
    }

    @GetMapping("/me")
    public SessionResponse me(Authentication authentication) {
        var identity = (PatientIdentity) authentication.getPrincipal();
        return SessionResponse.from(identity, patientService.findAgeByPatientId(identity.patient().id()).orElse(null));
    }

    @PostMapping("/logout")
    public ResponseEntity<Void> logout(@RequestHeader("Authorization") String authorization) {
        service.logout(authorization.substring(7));
        return ResponseEntity.noContent().build();
    }

    @PatchMapping("/me")
    public PatientResponse updateProfile(Authentication authentication,
                                         @Valid @RequestBody UpdatePatientRequest request) {
        var identity = (PatientIdentity) authentication.getPrincipal();
        var patient = patientService.updateProfile(identity.patient().id(), request.toData());
        return PatientResponse.from(patient, patientService.findAgeByPatientId(patient.id()).orElse(null));
    }

    @ExceptionHandler(RegistrationException.class)
    public ResponseEntity<RegistrationController.RegistrationError> error(RegistrationException exception) {
        int status = switch (exception.code()) {
            case "INVALID_CREDENTIALS" -> 401;
            case "EMAIL_NOT_VERIFIED" -> 403;
            case "PATIENT_NOT_FOUND" -> 404;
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
