package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.PasswordHasher;
import org.springframework.security.crypto.password.PasswordEncoder;
public class SpringPasswordHasher implements PasswordHasher {
    private final PasswordEncoder encoder;
    public SpringPasswordHasher(PasswordEncoder encoder) { this.encoder = encoder; }
    @Override public String encode(CharSequence password) { return encoder.encode(password); }
    @Override public boolean matches(CharSequence password, String encoded) { return encoder.matches(password, encoded); }
    @Override public boolean upgradeEncoding(String encoded) { return encoder.upgradeEncoding(encoded); }
}
