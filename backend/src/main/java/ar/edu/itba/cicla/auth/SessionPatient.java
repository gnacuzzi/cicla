package ar.edu.itba.cicla.auth;

import java.time.LocalDate;

public record SessionPatient(long id, String firstName, String lastName, String email,
                             LocalDate birthDate, String status) {}
