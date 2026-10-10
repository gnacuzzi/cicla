package ar.edu.itba.cicla.auth;

import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.OptBoolean;

public record RegisterRequest(String firstName, String lastName, String email,
                              @JsonFormat(pattern = "uuuu-MM-dd", lenient = OptBoolean.FALSE)
                              LocalDate birthDate, String password) {
    @Override
    public String toString() {
        return "RegisterRequest[redacted]";
    }
}
