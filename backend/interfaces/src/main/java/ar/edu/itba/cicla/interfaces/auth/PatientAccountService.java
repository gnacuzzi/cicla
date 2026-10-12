package ar.edu.itba.cicla.interfaces.auth;

import java.util.Optional;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.UpdatePatientData;

public interface PatientAccountService {
    /** Returns the age in completed years, or empty if no birth date is available.
     * For February 29 births, the age increases on March 1 in non-leap years.
     */
    Optional<Integer> findAgeByPatientId(long patientId);
    PatientAccount updateProfile(long patientId, UpdatePatientData request);
}
