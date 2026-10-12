package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

public record AnalysisDocument(AnalysisDocumentMetadata metadata, byte[] content) {
    public AnalysisDocument {
        Objects.requireNonNull(metadata, "metadata");
        Objects.requireNonNull(content, "content");
        content = content.clone();
    }

    @Override
    public byte[] content() {
        return content.clone();
    }
}

