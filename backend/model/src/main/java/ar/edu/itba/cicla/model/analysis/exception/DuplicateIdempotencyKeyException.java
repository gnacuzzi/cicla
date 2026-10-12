package ar.edu.itba.cicla.model.analysis.exception;

public class DuplicateIdempotencyKeyException extends RuntimeException {
    public DuplicateIdempotencyKeyException() { super("An analysis with this idempotency key already exists"); }
}
