package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordResetService;
import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.webapp.mail.PasswordResetPage;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
public class PasswordResetPageController {
    private final PasswordResetService service;

    public PasswordResetPageController(PasswordResetService service) { this.service = service; }

    @GetMapping(value = "/reset-password", produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> landing(@RequestParam(defaultValue = "") String token) {
        var result = service.inspect(token);
        return html(status(result), PasswordResetPage.render(result, token));
    }

    @PostMapping(value = "/reset-password", consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> reset(@RequestParam(defaultValue = "") String token,
            @RequestParam(defaultValue = "") String password,
            @RequestParam(defaultValue = "") String confirmPassword) {
        if (!password.equals(confirmPassword)) {
            var result = service.inspect(token);
            if (result != PasswordResetResult.PENDING) return html(status(result), PasswordResetPage.render(result, token));
            return html(400, PasswordResetPage.passwordError(token, "Las contraseñas no coinciden."));
        }
        try {
            var result = service.reset(token, password);
            return html(status(result), PasswordResetPage.render(result, token));
        } catch (RegistrationException exception) {
            return html(400, PasswordResetPage.passwordError(token, exception.getMessage() + " "
                    + exception.fieldErrors().getOrDefault("password", "")));
        }
    }

    @PostMapping(value = "/reset-password/request", consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> request(@RequestParam(defaultValue = "") String email) {
        try {
            service.request(email);
            return html(202, PasswordResetPage.requested());
        } catch (RegistrationException exception) {
            int status = switch (exception.code()) { case "MAIL_SEND_FAILED", "MAIL_NOT_CONFIGURED" -> 503; default -> 400; };
            return html(status, PasswordResetPage.requestError(exception.getMessage() + " "
                    + exception.fieldErrors().getOrDefault("email", "")));
        }
    }

    private int status(PasswordResetResult result) {
        return switch (result) { case INVALID -> 400; case EXPIRED, USED -> 410; default -> 200; };
    }

    private ResponseEntity<String> html(int status, String body) {
        return ResponseEntity.status(status).contentType(MediaType.parseMediaType("text/html;charset=UTF-8"))
                .header("Cache-Control", "no-store").header("Referrer-Policy", "no-referrer")
                .header("X-Content-Type-Options", "nosniff").header("X-Frame-Options", "DENY")
                .header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'")
                .body(body);
    }
}
