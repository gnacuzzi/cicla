package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.VerificationResult;
public interface VerificationService {
    boolean sendInitial(long id, String firstName, String email);
    void resend(String email);
    VerificationResult inspect(String token);
    VerificationResult verify(String token);
}
