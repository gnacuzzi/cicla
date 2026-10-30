package ar.edu.itba.cicla.webapp.mail;

import ar.edu.itba.cicla.model.auth.VerificationResult;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.springframework.core.io.ClassPathResource;
import org.springframework.web.util.HtmlUtils;

public final class VerificationPage {
    private static final String TEMPLATE = load();
    private VerificationPage() {}

    public static String render(VerificationResult result, String token) {
        return switch (result) {
            case PENDING -> page("Confirmá tu email", "&#9993;", """
                    <p>Estás a un paso de confirmar tu cuenta en Cicla.</p>
                    <form method="post" action="/verify-email">
                      <input type="hidden" name="token" value="%s">
                      <button type="submit">Verificar email</button>
                    </form><p>Este enlace vence en 24 horas desde que se envió el correo.</p>
                    """.formatted(HtmlUtils.htmlEscape(token)));
            case VERIFIED -> page("Tu email fue verificado", "&#10003;", """
                    <p>Tu correo quedó confirmado y la creación de tu cuenta está completa.</p>
                    <p>Podés cerrar esta página y volver a Cicla. Ya podés iniciar sesión.</p>
                    """);
            case USED -> page("Tu email ya está verificado", "&#10003;", """
                    <p>Este enlace ya se utilizó. Tu correo está confirmado y no necesitás verificarlo otra vez.</p>
                    <p>Podés cerrar esta página y volver a Cicla.</p>
                    """);
            case EXPIRED -> page("El enlace venció", "&#9993;", "<p>Por seguridad, el enlace dura 24 horas. Pedí otro correo para confirmar tu cuenta.</p>" + resendForm());
            case INVALID -> page("El enlace no es válido", "&#9993;", "<p>El enlace está incompleto o fue reemplazado por uno nuevo. Abrí el último correo de Cicla o pedí otro.</p>" + resendForm());
        };
    }

    public static String resendSuccess() {
        return page("Revisá tu correo", "&#9993;", """
                <p>Si el email corresponde a una cuenta pendiente, intentaremos enviar un nuevo enlace de verificación.</p>
                <p>Revisá también spam. Si acabás de pedir un correo, esperá al menos un minuto antes de volver a intentar.</p>
                """);
    }

    public static String error(String message) {
        return page("No pudimos enviar el correo", "&#9993;", "<p>" + HtmlUtils.htmlEscape(message) + "</p>" + resendForm());
    }

    private static String resendForm() {
        return """
                <form method="post" action="/verify-email/resend">
                  <label for="email">Email *</label>
                  <input id="email" name="email" type="email" maxlength="254" autocomplete="email" required>
                  <button type="submit">Reenviar correo</button>
                </form>
                """;
    }

    private static String page(String title, String icon, String content) {
        boolean success = "&#10003;".equals(icon);
        String mark = success ? """
                <div class="success-mark" aria-hidden="true">
                  <svg viewBox="0 0 120 120" width="120" height="120" focusable="false">
                    <g class="success-circles">
                      <circle cx="60" cy="60" r="56" fill="#FBE8ED"/>
                      <circle cx="60" cy="60" r="44" fill="#F2C2CB" opacity=".7"/>
                      <circle cx="60" cy="60" r="32" fill="#9B3D57"/>
                    </g>
                    <path class="success-check" d="M46 60 L56 70 L76 49" pathLength="1"
                      fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
                  </svg>
                </div>
                """ : "<div class=\"icon\" aria-hidden=\"true\">" + icon + "</div>";
        return TEMPLATE.replace("{{title}}", HtmlUtils.htmlEscape(title))
                .replace("{{stateClass}}", success ? "success" : "")
                .replace("{{icon}}", mark).replace("{{content}}", content);
    }

    private static String load() {
        try (var stream = new ClassPathResource("mail/verification-page.html").getInputStream()) {
            return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException exception) { throw new IllegalStateException("Cannot load verification page template"); }
    }
}
