package ar.edu.itba.cicla.model.analysis.exception;

public class IdempotencyKeyReusedException extends RuntimeException {
    public IdempotencyKeyReusedException() { super("The idempotency key was already used with another document"); }
}
