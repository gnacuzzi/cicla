package ar.edu.itba.cicla.webapp.mail;

import java.io.IOException;
import org.junit.jupiter.api.Test;
import org.springframework.boot.autoconfigure.AutoConfigurations;
import org.springframework.boot.autoconfigure.mail.MailSenderAutoConfiguration;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.core.io.ClassPathResource;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.JavaMailSenderImpl;
import static org.junit.jupiter.api.Assertions.*;

class MailConfigurationTest {
    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withConfiguration(AutoConfigurations.of(MailSenderAutoConfiguration.class))
            .withUserConfiguration(MailConfig.class);

    private ApplicationContextRunner smtpProfile() {
        return runner.withInitializer(context -> {
            context.getEnvironment().setActiveProfiles("smtp");
            try {
                var sources = new YamlPropertySourceLoader().load("smtp",
                        new ClassPathResource("application-smtp.yml"));
                sources.forEach(source -> context.getEnvironment().getPropertySources().addLast(source));
            } catch (IOException exception) { throw new IllegalStateException(exception); }
        });
    }

    @Test
    void defaultDemoDoesNotRequireAnSmtpAccount() {
        runner.run(context -> {
            assertNull(context.getStartupFailure());
            assertTrue(context.getBeansOfType(JavaMailSender.class).isEmpty());
        });
    }

    @Test
    void smtpRequiresEncryptedTransportAndBoundedTimeoutsWithoutSendingMail() {
        smtpProfile().withPropertyValues("MAIL_USERNAME=cicla-test@example.com", "MAIL_PASSWORD=test-only-secret")
                .run(context -> {
                    assertNull(context.getStartupFailure());
                    var sender = context.getBean(JavaMailSenderImpl.class);
                    assertEquals("smtp.gmail.com", sender.getHost());
                    assertEquals(587, sender.getPort());
                    assertEquals("cicla-test@example.com", sender.getUsername());
                    assertEquals("test-only-secret", sender.getPassword());
                    assertEquals("UTF-8", sender.getDefaultEncoding());
                    assertEquals("cicla-test@example.com", context.getEnvironment().getProperty("cicla.mail.from"));
                    assertEquals("cicla-test@example.com", context.getBean(MailConfig.SenderIdentity.class).from());
                    assertEquals(context.getEnvironment().getProperty("cicla.mail.verification-base-url"),
                            context.getEnvironment().getProperty("cicla.mail.password-reset-base-url"));
                    var properties = sender.getJavaMailProperties();
                    for (String key : new String[]{"mail.smtp.auth", "mail.smtp.starttls.enable",
                            "mail.smtp.starttls.required", "mail.smtp.ssl.checkserveridentity"})
                        assertEquals("true", properties.getProperty(key));
                    for (String key : new String[]{"mail.smtp.connectiontimeout", "mail.smtp.timeout",
                            "mail.smtp.writetimeout"}) assertEquals("5000", properties.getProperty(key));
                    assertEquals("false", properties.getProperty("mail.debug"));
                    assertEquals("TLSv1.2 TLSv1.3", properties.getProperty("mail.smtp.ssl.protocols"));
                });
    }

    @Test
    void smtpProfileFailsWhenCredentialsAreMissing() {
        smtpProfile().run(context -> assertNotNull(context.getStartupFailure()));
    }

    @Test
    void smtpProfileRejectsEmptyCredentials() {
        smtpProfile().withPropertyValues("MAIL_USERNAME=cicla-test@example.com", "MAIL_PASSWORD= ")
                .run(context -> assertNotNull(context.getStartupFailure()));
    }
}
