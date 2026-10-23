package ar.edu.itba.cicla.model.contraception;

import java.time.Instant;

public record ContraceptiveSelection(long id, long patientId, ContraceptiveMethod method,
                                     String methodName, Instant selectedAt, Instant endedAt) {
    public boolean current() {
        return endedAt == null;
    }
}
