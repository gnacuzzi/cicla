package ar.edu.itba.cicla.mail;

import jakarta.mail.MessagingException;
import org.springframework.context.annotation.Profile;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Component;

@Component
@Profile("smtp")
public class VerificationMailer {
    private final JavaMailSender sender;
    private final MailConfig.SenderIdentity identity;

    public VerificationMailer(JavaMailSender sender, MailConfig.SenderIdentity identity) {
        this.sender = sender;
        this.identity = identity;
    }

    public void send(String email, String firstName, String link) {
        try {
            var message = sender.createMimeMessage();
            var helper = new MimeMessageHelper(message, true, "UTF-8");
            helper.setFrom(identity.from(), "Cicla");
            helper.setTo(email);
            helper.setSubject("Cicla — verificá tu email");
            helper.setText(VerificationEmail.text(firstName, link), VerificationEmail.html(firstName, link));
            sender.send(message);
        } catch (MessagingException | java.io.UnsupportedEncodingException | MailException exception) {
            // SMTP exceptions may embed addresses, message bodies or provider details.
            throw new ar.edu.itba.cicla.auth.RegistrationException("MAIL_SEND_FAILED",
                    "No pudimos enviar el correo de verificación. Intentá de nuevo en unos minutos.", java.util.Map.of());
        }
    }
}
