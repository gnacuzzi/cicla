package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegisteredPatient;
import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonFormat;

public record PatientAccountResponse(long id, String firstName, String lastName,
                                     String email,
                                     @JsonFormat(shape = JsonFormat.Shape.STRING, pattern = "uuuu-MM-dd")
                                     LocalDate birthDate, String status, boolean verificationEmailSent) {
    public static PatientAccountResponse from(RegisteredPatient patient) {
        return new PatientAccountResponse(patient.id(), patient.firstName(), patient.lastName(), patient.email(),
                patient.birthDate(), patient.status(), patient.verificationEmailSent());
    }
}
