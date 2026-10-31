package ar.edu.itba.cicla.model.analysis.exception;

/** Fallos operativos recuperables; nunca se convierten en un análisis FAILED. */
public final class PdfProcessingException extends RuntimeException {
    public enum Reason { PDF_PROCESSING_BUSY, PDF_PROCESSING_TIMEOUT, PDF_PROCESSING_UNAVAILABLE }
    private final Reason reason;

    public PdfProcessingException(Reason reason) {
        super(switch (reason) {
            case PDF_PROCESSING_BUSY -> "Estamos procesando otros documentos. Reintentá esta carga en unos segundos.";
            case PDF_PROCESSING_TIMEOUT -> "El PDF demoró demasiado en procesarse. Podés reintentar esta carga.";
            case PDF_PROCESSING_UNAVAILABLE -> "No pudimos procesar el PDF en este momento. Reintentá esta carga.";
        });
        this.reason = reason;
    }
    public Reason reason() { return reason; }
}
