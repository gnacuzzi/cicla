package ar.edu.itba.cicla.model.analysis.exception;

/** Motivos de rechazo de un documento; los nombres coinciden con los códigos de error del contrato. */
public enum DocumentRejectionReason {
    UNSUPPORTED_DOCUMENT_TYPE,
    DOCUMENT_TOO_LARGE,
    INVALID_PDF,
    PASSWORD_PROTECTED_PDF,
    PDF_PROCESSING_LIMIT_EXCEEDED
}
