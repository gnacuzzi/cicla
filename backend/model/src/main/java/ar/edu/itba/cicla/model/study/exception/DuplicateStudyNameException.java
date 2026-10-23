package ar.edu.itba.cicla.model.study.exception;

public class DuplicateStudyNameException extends RuntimeException {
    public DuplicateStudyNameException() {
        super("Ya tenés un estudio con ese nombre. Elegí otro nombre.");
    }
}
