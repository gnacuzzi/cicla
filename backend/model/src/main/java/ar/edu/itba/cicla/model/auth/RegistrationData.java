package ar.edu.itba.cicla.model.auth;

import java.time.LocalDate;
public record RegistrationData(String firstName, String lastName, String email,
                               LocalDate birthDate, String password) {
    @Override public String toString() { return "RegistrationData[redacted]"; }
}
