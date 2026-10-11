package ar.edu.itba.cicla.auth;

import java.time.LocalDate;
import com.fasterxml.jackson.annotation.JsonFormat;

public record PatientAccountResponse(long id, String firstName, String lastName,
                                     String email,
                                     @JsonFormat(shape = JsonFormat.Shape.STRING, pattern = "uuuu-MM-dd")
                                     LocalDate birthDate, String status, boolean verificationEmailSent) {}
