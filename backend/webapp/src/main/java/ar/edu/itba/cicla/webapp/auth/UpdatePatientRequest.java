package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.UpdatePatientData;
import java.time.LocalDate;

public record UpdatePatientRequest(String firstName, String lastName, LocalDate birthDate) {
    public UpdatePatientData toData() { return new UpdatePatientData(firstName, lastName, birthDate); }
}
