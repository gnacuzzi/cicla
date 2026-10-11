package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.RegisteredPatient;
import ar.edu.itba.cicla.model.auth.RegistrationData;
public interface RegistrationService {
    RegisteredPatient register(RegistrationData request);
}
