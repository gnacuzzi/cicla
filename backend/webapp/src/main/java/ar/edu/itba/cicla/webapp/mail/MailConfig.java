package ar.edu.itba.cicla.webapp.mail;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Profile;
import org.springframework.core.env.Environment;

@Configuration
@Profile("smtp")
public class MailConfig {
    @Bean
    public SenderIdentity mailSenderIdentity(Environment environment) {
        String username = required(environment, "MAIL_USERNAME");
        required(environment, "MAIL_PASSWORD");
        String from = environment.getProperty("MAIL_FROM", username);
        if (from.isBlank()) throw new IllegalStateException("MAIL_FROM must not be blank");
        return new SenderIdentity(from);
    }

    private String required(Environment environment, String key) {
        String value = environment.getRequiredProperty(key);
        if (value.isBlank()) throw new IllegalStateException(key + " must not be blank");
        return value;
    }

    public record SenderIdentity(String from) {}
}
