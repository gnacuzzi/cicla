package ar.edu.itba.cicla.webapp.mail;

import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.springframework.core.io.ClassPathResource;
import org.springframework.web.util.HtmlUtils;

public final class PasswordResetPage {
    private static final String TEMPLATE = load();
    private PasswordResetPage() {}

    public static String render(PasswordResetResult result, String token) {
        return switch (result) {
            case PENDING -> page("Elegí tu nueva contraseña", passwordForm(token));
            case RESET -> page("Tu contraseña fue actualizada", "<p>Podés cerrar esta página y volver a Cicla para iniciar sesión con tu nueva contraseña.</p><p>Si tu email todavía está pendiente de verificación, verificá tu correo antes de iniciar sesión.</p>");
            case USED -> page("Este enlace ya se utilizó", "<p>Pedí otro correo si necesitás volver a cambiar tu contraseña.</p>" + requestForm());
            case EXPIRED -> page("El enlace venció", "<p>Por seguridad, el enlace dura 30 minutos. Pedí otro correo para cambiar tu contraseña.</p>" + requestForm());
            case INVALID -> page("El enlace no es válido", "<p>Abrí el último correo de Cicla o pedí un nuevo enlace de recuperación.</p>" + requestForm());
        };
    }

    public static String passwordError(String token, String message) {
        return page("Revisá tu nueva contraseña", error(message) + passwordForm(token));
    }

    public static String requestError(String message) {
        return page("No pudimos enviar el correo", error(message) + requestForm());
    }

    public static String requested() {
        return page("Revisá tu correo", "<p>Si el email corresponde a una cuenta, intentaremos enviar un enlace para cambiar tu contraseña.</p><p>Revisá también spam. Esperá al menos un minuto antes de volver a pedir un correo.</p>");
    }

    private static String error(String message) {
        return "<p role=\"alert\">" + HtmlUtils.htmlEscape(message) + "</p>";
    }

    private static String passwordForm(String token) {
        return """
                <p>Usá entre 8 y 128 caracteres y evitá contraseñas comunes. Este enlace vence en 30 minutos desde que se pidió el correo.</p>
                <form method="post" action="/reset-password">
                  <input type="hidden" name="token" value="%s">
                  <label for="password">Nueva contraseña</label>
                  <input id="password" name="password" type="password" minlength="8" maxlength="128" autocomplete="new-password" required>
                  <label for="confirmPassword">Confirmá la nueva contraseña</label>
                  <input id="confirmPassword" name="confirmPassword" type="password" minlength="8" maxlength="128" autocomplete="new-password" required>
                  <button type="submit">Cambiar contraseña</button>
                </form>
                """.formatted(HtmlUtils.htmlEscape(token));
    }

    private static String requestForm() {
        return """
                <form method="post" action="/reset-password/request">
                  <label for="email">Email</label>
                  <input id="email" name="email" type="email" maxlength="254" autocomplete="email" required>
                  <button type="submit">Enviar correo de recuperación</button>
                </form>
                """;
    }

    private static String page(String title, String content) {
        return TEMPLATE.replace("{{title}}", HtmlUtils.htmlEscape(title)).replace("{{content}}", content);
    }

    private static String load() {
        try (var stream = new ClassPathResource("mail/password-reset-page.html").getInputStream()) {
            return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException exception) { throw new IllegalStateException("Cannot load password reset page template", exception); }
    }
}
