package ar.edu.itba.cicla.interfaces.auth;


public interface PasswordHasher {
    String encode(CharSequence password);
    boolean matches(CharSequence password, String encodedPassword);
    boolean upgradeEncoding(String encodedPassword);
}
