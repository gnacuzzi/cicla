package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.ReferenceRange;

public record ReferenceRangeResponse(String minimum, String maximum, String originalText) {
    public static ReferenceRangeResponse from(ReferenceRange range) {
        return range == null ? null
                : new ReferenceRangeResponse(range.minimum(), range.maximum(), range.originalText());
    }
}
