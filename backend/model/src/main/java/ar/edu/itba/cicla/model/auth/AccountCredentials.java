package ar.edu.itba.cicla.model.auth;


public record AccountCredentials(PatientAccount patient, String hash) {
    @Override public String toString() { return "AccountCredentials[redacted]"; }
}
