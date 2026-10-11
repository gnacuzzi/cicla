package ar.edu.itba.cicla.webapp.mail;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.springframework.core.io.ClassPathResource;
import org.springframework.web.util.HtmlUtils;

public final class VerificationEmail {
    private static final String TEMPLATE = load();
    private VerificationEmail() {}

    public static String html(String firstName, String link) {
        return TEMPLATE.replace("{{firstName}}", HtmlUtils.htmlEscape(firstName, "UTF-8"))
                .replace("{{verificationLink}}", HtmlUtils.htmlEscape(link, "UTF-8"));
    }

    public static String text(String firstName, String link) {
        return "Hola, " + firstName + ".\n\nConfirmá tu email para completar la creación de tu cuenta en Cicla.\n\n"
                + "Verificar email: " + link + "\n\nEl enlace vence en 24 horas y se puede usar una sola vez.\n"
                + "Si no creaste esta cuenta, podés ignorar este correo.\n\nCicla";
    }

    private static String load() {
        try (var stream = new ClassPathResource("mail/verify-email.html").getInputStream()) {
            return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException exception) { throw new IllegalStateException("Cannot load verification email template"); }
    }
}
