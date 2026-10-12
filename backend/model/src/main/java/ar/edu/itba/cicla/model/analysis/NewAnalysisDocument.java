package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

public record NewAnalysisDocument(String fileName, String contentType, byte[] content) {
    public NewAnalysisDocument {
        Objects.requireNonNull(fileName, "fileName");
        Objects.requireNonNull(contentType, "contentType");
        Objects.requireNonNull(content, "content");
        content = content.clone();
    }

    @Override
    public byte[] content() {
        return content.clone();
    }
}

