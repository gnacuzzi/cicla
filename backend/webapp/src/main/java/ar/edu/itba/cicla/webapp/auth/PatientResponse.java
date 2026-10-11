package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.PatientAccount;
import java.time.LocalDate;
public record PatientResponse(long id, String firstName, String lastName, String email,
                              LocalDate birthDate, String status) {
    public static PatientResponse from(PatientAccount patient) {
        return new PatientResponse(patient.id(), patient.firstName(), patient.lastName(), patient.email(),
                patient.birthDate(), patient.status());
    }
}
