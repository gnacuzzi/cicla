package ar.edu.itba.cicla.model.analysis;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Objects;

/** Medición confirmada asociada de forma inequívoca a un biomarcador. */
public record BiomarkerMeasurement(LocalDate analysisDate, AnalysisResult result,
                                   AnalysisDocumentMetadata document, BigDecimal numericValue,
                                   String normalizedUnit, MeasurementPlot plot) {
    public BiomarkerMeasurement {
        Objects.requireNonNull(result, "result");
        Objects.requireNonNull(document, "document");
        if (plot != null && plot.eligibility() == PlotEligibility.ELIGIBLE
                && (numericValue == null || normalizedUnit == null || normalizedUnit.isBlank())) {
            throw new IllegalArgumentException("eligible measurements require a numeric value and normalized unit");
        }
    }

    /** La persistencia devuelve datos originales; el servicio completa la comparabilidad. */
    public BiomarkerMeasurement(LocalDate analysisDate, AnalysisResult result,
                                AnalysisDocumentMetadata document) {
        this(analysisDate, result, document, null, null, null);
    }
}
