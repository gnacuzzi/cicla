package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.PatientIdentity;
import java.time.Instant;
public record SessionResponse(PatientResponse patient, Instant expiresAt) {
    public static SessionResponse from(PatientIdentity identity, Integer age) {
        return new SessionResponse(PatientResponse.from(identity.patient(), age), identity.expiresAt());
    }
}
