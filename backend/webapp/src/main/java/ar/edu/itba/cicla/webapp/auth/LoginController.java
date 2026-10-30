package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.PatientAccountService;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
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

}
