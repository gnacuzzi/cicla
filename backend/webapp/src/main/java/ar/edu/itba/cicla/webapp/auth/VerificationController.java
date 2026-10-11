package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.VerificationService;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.webapp.mail.VerificationPage;
import java.util.Map;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
public class VerificationController {
    private final VerificationService service;
    public VerificationController(VerificationService service) { this.service = service; }

    @GetMapping(value = "/verify-email", produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> landing(@RequestParam(defaultValue = "") String token) {
        return html(200, VerificationPage.render(service.inspect(token), token));
    }

    @PostMapping(value = "/verify-email", consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> confirm(@RequestParam(defaultValue = "") String token) {
        var result = service.verify(token);
        int status = switch (result) { case INVALID -> 400; case EXPIRED -> 410; default -> 200; };
        return html(status, VerificationPage.render(result, token));
    }

    @PostMapping(value = "/verify-email/resend", consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> resendPage(@RequestParam(defaultValue = "") String email) {
        try {
            service.resend(email);
            return html(200, VerificationPage.resendSuccess());
        } catch (RegistrationException exception) {
            return html(503, VerificationPage.error(exception.getMessage()));
        }
    }

    @PostMapping("/api/auth/resend-verification")
    public ResponseEntity<?> resendApi(@RequestBody ResendRequest request) {
        try {
            service.resend(request.email());
            return ResponseEntity.accepted().header("Cache-Control", "no-store").body(Map.of(
                    "code", "VERIFICATION_REQUESTED", "message", "Si tu cuenta está pendiente, recibirás un correo de verificación."));
        } catch (RegistrationException exception) {
            return ResponseEntity.status(503).header("Cache-Control", "no-store").body(
                    new RegistrationController.RegistrationError(exception.code(), exception.getMessage(), exception.fieldErrors()));
        }
    }

    private ResponseEntity<String> html(int status, String body) {
        return ResponseEntity.status(status).contentType(MediaType.parseMediaType("text/html;charset=UTF-8"))
                .header("Cache-Control", "no-store")
                .header("Referrer-Policy", "no-referrer")
                .header("X-Content-Type-Options", "nosniff")
                .header("X-Frame-Options", "DENY")
                .header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'")
                .body(body);
    }

    public record ResendRequest(String email) {
        @Override public String toString() { return "ResendRequest[redacted]"; }
    }
}
