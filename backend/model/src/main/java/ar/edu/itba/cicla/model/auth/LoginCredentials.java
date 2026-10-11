package ar.edu.itba.cicla.model.auth;


public record LoginCredentials(String email, String password) {
    @Override public String toString() { return "LoginCredentials[redacted]"; }
}
