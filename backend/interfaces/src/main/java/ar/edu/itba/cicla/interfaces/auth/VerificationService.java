package ar.edu.itba.cicla.interfaces.auth;

import ar.edu.itba.cicla.model.auth.VerificationResult;
import ar.edu.itba.cicla.model.auth.VerificationEmail;
import java.util.Optional;

public interface VerificationService {
    /** Guarda el digest del token dentro de la transacción del alta; vacío sin SMTP. */
    Optional<VerificationEmail> prepareInitial(long id, String firstName, String email);
    /** Fuera de transacciones; false si falla el envío. No revierte la cuenta ya creada. */
    boolean sendInitial(VerificationEmail email);
    /**
     * Reserva token/cooldown antes de SMTP. No revela existencia ni fallo de entrega;
     * tras 60 s puede pedirse otro token, que reemplaza al anterior incluso si no se envió.
     */
    void resend(String email);
    VerificationResult inspect(String token);
    VerificationResult verify(String token);
}
