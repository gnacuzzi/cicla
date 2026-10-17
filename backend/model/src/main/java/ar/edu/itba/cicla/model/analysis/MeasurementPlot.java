package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

/** Decisión de graficabilidad y serie comparable asignada por el servicio. */
public record MeasurementPlot(PlotEligibility eligibility, String seriesKey,
                              PlotExclusionReason exclusionReason) {
    public MeasurementPlot {
        Objects.requireNonNull(eligibility, "eligibility");
        if (eligibility == PlotEligibility.ELIGIBLE
                && (seriesKey == null || seriesKey.isBlank() || exclusionReason != null)) {
            throw new IllegalArgumentException("plot eligibility is inconsistent");
        }
        if (eligibility == PlotEligibility.INELIGIBLE
                && (seriesKey != null || exclusionReason == null)) {
            throw new IllegalArgumentException("plot eligibility is inconsistent");
        }
    }

    public static MeasurementPlot eligible(String seriesKey) {
        return new MeasurementPlot(PlotEligibility.ELIGIBLE, seriesKey, null);
    }

    public static MeasurementPlot ineligible(PlotExclusionReason reason) {
        return new MeasurementPlot(PlotEligibility.INELIGIBLE, null, Objects.requireNonNull(reason, "reason"));
    }
}
