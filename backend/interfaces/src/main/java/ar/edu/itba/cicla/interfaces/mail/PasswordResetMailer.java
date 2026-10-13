package ar.edu.itba.cicla.interfaces.mail;

public interface PasswordResetMailer {
    void send(String email, String firstName, String link);
}
