package ar.edu.itba.cicla.webapp.mail;

import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetDao;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetService;
import ar.edu.itba.cicla.interfaces.mail.PasswordResetMailer;
import ar.edu.itba.cicla.interfaces.mail.VerificationMailer;
import ar.edu.itba.cicla.model.auth.PasswordResetAccount;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.services.auth.PasswordResetServiceImpl;
import jakarta.mail.Session;
import jakarta.mail.internet.MimeMessage;
import java.time.Clock;
import java.util.Optional;
import java.util.Properties;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class PasswordResetEmailTest {
    @Test
    void recoveryEmailEscapesNamesAndLinksAndExplainsExpiry() {
        String link = "https://cicla.example/reset-password?token=abc&other=1";
        String html = PasswordResetEmail.html("<Ana & Pérez>", link);
        assertTrue(html.contains("&lt;Ana &amp; Pérez&gt;"));
        assertTrue(html.contains("token=abc&amp;other=1"));
        assertTrue(html.contains("Cambiar contraseña"));
        assertTrue(html.contains("30 minutos"));
        assertFalse(html.contains("<Ana"));
        assertFalse(html.contains("{{"));
        assertTrue(PasswordResetEmail.text("Ana", link).contains(link));
        assertTrue(PasswordResetEmail.text("Ana", link).contains("una sola vez"));
    }

    @Test
    void recoveryMessageUsesExistingSenderAndHasBothAlternatives() throws Exception {
        var sender = mock(JavaMailSender.class);
        var message = new MimeMessage(Session.getInstance(new Properties()));
        when(sender.createMimeMessage()).thenReturn(message);
        var mailer = new SmtpPasswordResetMailer(sender, new MailConfig.SenderIdentity("sender@example.com"));
        mailer.send("ana@example.com", "Ana", "https://cicla.example/reset-password?token=test");
        message.saveChanges();
        assertEquals("Cicla — recuperá tu contraseña", message.getSubject());
        assertEquals("sender@example.com", ((jakarta.mail.internet.InternetAddress) message.getFrom()[0]).getAddress());
        assertEquals("ana@example.com", ((jakarta.mail.internet.InternetAddress) message.getAllRecipients()[0]).getAddress());
        var bytes = new java.io.ByteArrayOutputStream();
        message.writeTo(bytes);
        String mime = bytes.toString(java.nio.charset.StandardCharsets.UTF_8);
        assertTrue(mime.contains("multipart/alternative"));
        assertTrue(mime.contains("text/plain"));
        assertTrue(mime.contains("text/html"));
        verify(sender).send(message);
    }

    @Test
    void smtpFailuresDoNotExposeProviderDetailsOrTokens() {
        var sender = mock(JavaMailSender.class);
        when(sender.createMimeMessage()).thenReturn(new MimeMessage(Session.getInstance(new Properties())));
        doThrow(new MailSendException("PRIVATE SMTP token=secret-token")).when(sender).send(any(MimeMessage.class));
        var mailer = new SmtpPasswordResetMailer(sender, new MailConfig.SenderIdentity("sender@example.com"));
        var error = assertThrows(RegistrationException.class,
                () -> mailer.send("ana@example.com", "Ana", "https://cicla.example/reset-password?token=secret-token"));
        assertEquals("MAIL_SEND_FAILED", error.code());
        assertNull(error.getCause());
        assertFalse(error.getMessage().contains("PRIVATE"));
        assertFalse(error.getMessage().contains("secret-token"));
    }

    @Test
    void smtpProfileConnectsRecoveryServiceToSameSenderAsVerification() {
        var sender = mock(JavaMailSender.class);
        when(sender.createMimeMessage()).thenAnswer(invocation -> new MimeMessage(Session.getInstance(new Properties())));
        var dao = mock(PasswordResetDao.class);
        when(dao.lockAccount("ana@example.com")).thenReturn(Optional.of(new PasswordResetAccount(7L, "Ana", true, null)));
        new ApplicationContextRunner()
                .withInitializer(context -> context.getEnvironment().setActiveProfiles("smtp"))
                .withUserConfiguration(MailConfig.class, SmtpVerificationMailer.class,
                        SmtpPasswordResetMailer.class, PasswordResetServiceImpl.class)
                .withBean(JavaMailSender.class, () -> sender)
                .withBean(PasswordResetDao.class, () -> dao)
                .withBean(PasswordHasher.class, () -> mock(PasswordHasher.class))
                .withBean(Clock.class, Clock::systemUTC)
                .withBean(org.springframework.transaction.PlatformTransactionManager.class,
                        () -> mock(org.springframework.transaction.PlatformTransactionManager.class))
                .withPropertyValues("MAIL_USERNAME=sender@example.com", "MAIL_PASSWORD=test-only-secret",
                        "cicla.mail.verification-base-url=https://existing-cicla.example")
                .run(context -> {
                    assertNull(context.getStartupFailure());
                    assertEquals(1, context.getBeansOfType(PasswordResetMailer.class).size());
                    assertEquals(1, context.getBeansOfType(VerificationMailer.class).size());
                    context.getBean(PasswordResetService.class).request("ana@example.com");
                    var message = org.mockito.ArgumentCaptor.forClass(MimeMessage.class);
                    verify(sender).send(message.capture());
                    try {
                        assertEquals("Cicla — recuperá tu contraseña", message.getValue().getSubject());
                        var mime = new java.io.ByteArrayOutputStream();
                        message.getValue().writeTo(mime);
                        assertTrue(mime.toString(java.nio.charset.StandardCharsets.UTF_8)
                                .contains("https://existing-cicla.example/reset-password?token="));
                    } catch (Exception exception) { throw new AssertionError(exception); }
                });
    }

    @Test
    void defaultProfileDoesNotRegisterSmtpRecoveryAdapter() {
        new ApplicationContextRunner().withUserConfiguration(SmtpPasswordResetMailer.class)
                .run(context -> {
                    assertNull(context.getStartupFailure());
                    assertTrue(context.getBeansOfType(PasswordResetMailer.class).isEmpty());
                });
    }
}
