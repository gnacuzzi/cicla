package ar.edu.itba.cicla.webapp.mail;

import ar.edu.itba.cicla.model.auth.VerificationResult;
import jakarta.mail.Session;
import jakarta.mail.internet.MimeMessage;
import java.util.Properties;
import org.junit.jupiter.api.Test;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class VerificationEmailTest {
    @Test
    void templateEscapesNamesAndLinksAndIncludesAccessibleButtonAndExpiry() {
        String html = VerificationEmail.html("<Ana & Pérez>", "https://cicla.example/verify-email?token=abc&other=1");
        assertTrue(html.contains("&lt;Ana &amp; Pérez&gt;"));
        assertFalse(html.contains("<Ana"));
        assertTrue(html.contains("Verificar email"));
        assertTrue(html.contains("24 horas"));
        assertTrue(html.contains("token=abc&amp;other=1"));
        assertFalse(html.contains("{{"));
        assertFalse(html.contains("<script"));
        assertTrue(VerificationEmail.text("Ana", "https://cicla.example").contains("https://cicla.example"));
    }

    @Test
    void smtpMessageHasHtmlAndTextAlternativesAndNoPrivateErrors() throws Exception {
        var sender = mock(JavaMailSender.class);
        var message = new MimeMessage(Session.getInstance(new Properties()));
        when(sender.createMimeMessage()).thenReturn(message);
        var mailer = new SmtpVerificationMailer(sender, new MailConfig.SenderIdentity("sender@example.com"));
        mailer.send("ana@example.com", "Ana", "https://cicla.example/verify-email?token=test");
        message.saveChanges();
        assertEquals("Cicla — verificá tu email", message.getSubject());
        var bytes = new java.io.ByteArrayOutputStream();
        message.writeTo(bytes);
        String mime = bytes.toString(java.nio.charset.StandardCharsets.UTF_8);
        assertTrue(mime.contains("multipart/alternative"));
        assertTrue(mime.contains("text/plain"));
        assertTrue(mime.contains("text/html"));
        doThrow(new MailSendException("PRIVATE SMTP DETAILS")).when(sender).send(any(MimeMessage.class));
        var error = assertThrows(RegistrationException.class,
                () -> mailer.send("ana@example.com", "Ana", "https://cicla.example"));
        assertEquals("MAIL_SEND_FAILED", error.code());
        assertNull(error.getCause());
        assertFalse(error.getMessage().contains("PRIVATE"));
    }

    @Test
    void pageEscapesUntrustedTokenAndUsesNoExternalResources() {
        String page = VerificationPage.render(VerificationResult.PENDING, "\"/><script>bad</script>");
        assertFalse(page.contains("<script>"));
        assertTrue(page.contains("&quot;"));
        assertTrue(page.contains("method=\"post\""));
        assertFalse(page.contains("src=\"https://"));
    }
}
