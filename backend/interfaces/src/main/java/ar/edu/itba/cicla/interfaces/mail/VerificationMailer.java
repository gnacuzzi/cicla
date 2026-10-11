package ar.edu.itba.cicla.interfaces.mail;


public interface VerificationMailer {
    void send(String email, String firstName, String link);
}
