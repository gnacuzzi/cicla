package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.LoginCredentials;
public record LoginRequest(String email, String password) {
    public LoginCredentials toCredentials() { return new LoginCredentials(email, password); }
    @Override public String toString() { return "LoginRequest[redacted]"; }
}
