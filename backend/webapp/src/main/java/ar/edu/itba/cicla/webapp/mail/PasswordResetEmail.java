package ar.edu.itba.cicla.webapp.mail;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.springframework.core.io.ClassPathResource;
import org.springframework.web.util.HtmlUtils;

public final class PasswordResetEmail {
    private static final String TEMPLATE = load();
    private PasswordResetEmail() {}

    public static String html(String firstName, String link) {
        return TEMPLATE.replace("{{firstName}}", HtmlUtils.htmlEscape(firstName, "UTF-8"))
                .replace("{{resetLink}}", HtmlUtils.htmlEscape(link, "UTF-8"));
    }

    public static String text(String firstName, String link) {
        return "Hola, " + firstName + ".\n\nRecibimos un pedido para cambiar la contraseña de tu cuenta en Cicla.\n\n"
                + "Cambiar contraseña: " + link + "\n\nEl enlace vence en 30 minutos y se puede usar una sola vez.\n"
                + "Después de cambiarla, volvé a Cicla para iniciar sesión.\n"
                + "Si no pediste este cambio, podés ignorar este correo. Tu contraseña seguirá siendo la misma.\n\nCicla";
    }

    private static String load() {
        try (var stream = new ClassPathResource("mail/reset-password.html").getInputStream()) {
            return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException exception) { throw new IllegalStateException("Cannot load password reset email template", exception); }
    }
}
