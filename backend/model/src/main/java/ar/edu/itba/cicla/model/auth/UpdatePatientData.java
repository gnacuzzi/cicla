package ar.edu.itba.cicla.model.auth;

import java.time.LocalDate;

public record UpdatePatientData(String firstName, String lastName, LocalDate birthDate) {}
