package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.LoginCredentials;
import ar.edu.itba.cicla.model.auth.LoginResult;
import ar.edu.itba.cicla.model.auth.PatientIdentity;
import java.util.Optional;
public interface LoginService {
    LoginResult login(LoginCredentials request);
    Optional<PatientIdentity> authenticate(String token);
    void logout(String token);
}
