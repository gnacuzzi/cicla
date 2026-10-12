package ar.edu.itba.cicla.model.analysis;

import java.time.Instant;

public record AnalysisDocumentMetadata(long id, String fileName, String contentType,
                                       long sizeBytes, String sha256, Instant createdAt) {}

