package ar.edu.itba.cicla.interfaces.auth;

import java.time.LocalDate;
public interface PatientAccountDao {
    long create(String firstName, String lastName, LocalDate birthDate, String email, String passwordHash);
}
