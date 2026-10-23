package ar.edu.itba.cicla.model.study;

import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import java.time.Instant;
import java.util.Objects;

public record OtherStudy(long id, long patientId, String name,
                         AnalysisDocumentMetadata document, Instant createdAt) {
    public OtherStudy {
        Objects.requireNonNull(name, "name");
        Objects.requireNonNull(document, "document");
        Objects.requireNonNull(createdAt, "createdAt");
    }
}
