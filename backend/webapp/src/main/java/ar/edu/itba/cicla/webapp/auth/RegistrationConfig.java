package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import java.time.Clock;
import java.time.ZoneId;
import java.util.Map;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.crypto.password.Pbkdf2PasswordEncoder;
import org.springframework.security.crypto.password.DelegatingPasswordEncoder;

@Configuration
public class RegistrationConfig {
    @Bean
    public PasswordEncoder passwordEncoder() {
        var strengthened = new Pbkdf2PasswordEncoder("", 16, 600_000,
                Pbkdf2PasswordEncoder.SecretKeyFactoryAlgorithm.PBKDF2WithHmacSHA256);
        var encoder = new DelegatingPasswordEncoder("pbkdf2-sha256-600k",
                Map.of("pbkdf2-sha256-600k", strengthened));
        // Accounts created before strengthening have unprefixed Spring 5.8 hashes.
        encoder.setDefaultPasswordEncoderForMatches(Pbkdf2PasswordEncoder.defaultsForSpringSecurity_v5_8());
        return encoder;
    }

    @Bean
    public PasswordHasher passwordHasher(PasswordEncoder encoder) {
        return new SpringPasswordHasher(encoder);
    }

    @Bean
    public Clock registrationClock() {
        return Clock.system(ZoneId.of("America/Argentina/Buenos_Aires"));
    }
}
