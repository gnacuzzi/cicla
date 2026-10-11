package ar.edu.itba.cicla.model.auth;


import java.time.LocalDate;

public record PatientAccount(long id, String firstName, String lastName, String email,
                             LocalDate birthDate, String status) {}
