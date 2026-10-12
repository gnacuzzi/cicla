package ar.edu.itba.cicla.interfaces.auth;

import java.time.LocalDate;
import java.util.Optional;
import ar.edu.itba.cicla.model.auth.PatientAccount;

public interface PatientAccountDao {
    long create(String firstName, String lastName, LocalDate birthDate, String email, String passwordHash);

    /** Returns empty when the patient does not exist or has no recorded birth date. */
    Optional<LocalDate> findBirthDateByPatientId(long patientId);
    Optional<PatientAccount> updateProfile(long patientId, String firstName, String lastName, LocalDate birthDate);
}
