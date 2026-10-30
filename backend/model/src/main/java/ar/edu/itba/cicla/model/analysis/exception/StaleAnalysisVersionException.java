package ar.edu.itba.cicla.model.analysis.exception;

public class StaleAnalysisVersionException extends RuntimeException {
    public StaleAnalysisVersionException() {
        super("El análisis cambió desde que lo abriste. Volvé a cargarlo antes de guardar.");
    }
}
