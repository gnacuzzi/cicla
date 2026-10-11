package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.PatientIdentity;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.authentication.AuthenticationCredentialsNotFoundException;
public final class CurrentPatient {
    private CurrentPatient() {}
    public static long id() {
        var auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || !(auth.getPrincipal() instanceof PatientIdentity identity)) {
            throw new AuthenticationCredentialsNotFoundException("Patient session required");
        }
        return identity.patient().id();
    }
}
