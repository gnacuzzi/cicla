package ar.edu.itba.cicla.model.analysis.exception;

import java.util.Objects;

public class InvalidAnalysisDocumentException extends RuntimeException {
    private final DocumentRejectionReason reason;

    public InvalidAnalysisDocumentException(DocumentRejectionReason reason, String message) {
        super(message);
        this.reason = Objects.requireNonNull(reason, "reason");
    }

    public DocumentRejectionReason reason() { return reason; }
}
