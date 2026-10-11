package ar.edu.itba.cicla.auth;

import java.time.Instant;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.authentication.AuthenticationCredentialsNotFoundException;

public record PatientIdentity(SessionPatient patient, Instant expiresAt) {
    public static long currentId() {
        var auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !auth.isAuthenticated() || !(auth.getPrincipal() instanceof PatientIdentity identity))
            throw new AuthenticationCredentialsNotFoundException("Patient session required");
        return identity.patient().id();
    }
}
