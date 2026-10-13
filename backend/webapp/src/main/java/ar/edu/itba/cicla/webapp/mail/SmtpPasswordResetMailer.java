package ar.edu.itba.cicla.webapp.mail;

import ar.edu.itba.cicla.interfaces.mail.PasswordResetMailer;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import jakarta.mail.MessagingException;
import java.util.Map;
import org.springframework.context.annotation.Profile;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Component;

@Component
@Profile("smtp")
public class SmtpPasswordResetMailer implements PasswordResetMailer {
    private final JavaMailSender sender;
    private final MailConfig.SenderIdentity identity;

    public SmtpPasswordResetMailer(JavaMailSender sender, MailConfig.SenderIdentity identity) {
        this.sender = sender;
        this.identity = identity;
    }

    @Override
    public void send(String email, String firstName, String link) {
        try {
            var message = sender.createMimeMessage();
            var helper = new MimeMessageHelper(message, true, "UTF-8");
            helper.setFrom(identity.from(), "Cicla");
            helper.setTo(email);
            helper.setSubject("Cicla — recuperá tu contraseña");
            helper.setText(PasswordResetEmail.text(firstName, link), PasswordResetEmail.html(firstName, link));
            sender.send(message);
        } catch (MessagingException | java.io.UnsupportedEncodingException | MailException exception) {
            // Do not expose addresses, tokens or SMTP provider details in errors.
            throw new RegistrationException("MAIL_SEND_FAILED",
                    "No pudimos enviar el correo de recuperación. Intentá de nuevo en unos minutos.", Map.of());
        }
    }
}
