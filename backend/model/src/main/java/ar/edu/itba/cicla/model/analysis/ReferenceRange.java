package ar.edu.itba.cicla.model.analysis;

public record ReferenceRange(String minimum, String maximum, String originalText,
                             Boolean minimumInclusive, Boolean maximumInclusive) {
    public ReferenceRange(String minimum, String maximum, String originalText) {
        this(minimum, maximum, originalText, minimum == null ? null : true, maximum == null ? null : true);
    }
}

