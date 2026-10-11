package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationData;
import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.OptBoolean;

public record RegisterRequest(String firstName, String lastName, String email,
                              @JsonFormat(pattern = "uuuu-MM-dd", lenient = OptBoolean.FALSE)
                              LocalDate birthDate, String password) {
    public RegistrationData toData() {
        return new RegistrationData(firstName, lastName, email, birthDate, password);
    }

    @Override
    public String toString() {
        return "RegisterRequest[redacted]";
    }
}
