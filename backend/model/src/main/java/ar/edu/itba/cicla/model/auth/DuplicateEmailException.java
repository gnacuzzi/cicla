package ar.edu.itba.cicla.model.auth;


public class DuplicateEmailException extends RuntimeException {
    public DuplicateEmailException() { super("An account with this email already exists"); }
}
