package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import ar.edu.itba.cicla.model.analysis.MeasurementPlot;
import ar.edu.itba.cicla.model.analysis.PlotExclusionReason;
import java.math.BigDecimal;
import java.util.Optional;

/** Aplica las reglas canonicas de comparabilidad a una medicion de laboratorio. */
public final class BiomarkerMeasurementEvaluator {
    private BiomarkerMeasurementEvaluator() {}

    public static BiomarkerMeasurement evaluate(BiomarkerDefinition biomarker,
                                                 BiomarkerMeasurement measurement) {
        var result = measurement.result();
        Optional<BigDecimal> numericValue = result.valueType() == AnalysisValueType.NUMERIC
                ? LaboratoryNumberParser.parse(result.value())
                : Optional.empty();
        Optional<BiomarkerUnit> unit = BiomarkerUnitResolver.resolve(biomarker, result.unit());

        MeasurementPlot plot = exclusionReason(measurement, numericValue, unit)
                .map(MeasurementPlot::ineligible)
                .orElseGet(() -> MeasurementPlot.eligible(
                        biomarker.code() + "|" + unit.orElseThrow().unitKey()));

        return new BiomarkerMeasurement(measurement.analysisDate(), result, measurement.document(),
                numericValue.orElse(null), unit.map(BiomarkerUnit::normalizedUnit).orElse(null), plot);
    }

    private static Optional<PlotExclusionReason> exclusionReason(
            BiomarkerMeasurement measurement, Optional<BigDecimal> numericValue,
            Optional<BiomarkerUnit> unit) {
        AssociationStatus association = measurement.result().association().status();
        if (association == AssociationStatus.AMBIGUOUS) {
            return Optional.of(PlotExclusionReason.AMBIGUOUS_ASSOCIATION);
        }
        if (association == AssociationStatus.UNMATCHED) {
            return Optional.of(PlotExclusionReason.UNMATCHED_BIOMARKER);
        }
        if (measurement.analysisDate() == null) {
            return Optional.of(PlotExclusionReason.MISSING_ANALYSIS_DATE);
        }
        if (measurement.result().valueType() == AnalysisValueType.NUMERIC_BOUND) {
            return Optional.of(PlotExclusionReason.BOUNDED_VALUE);
        }
        if (measurement.result().valueType() != AnalysisValueType.NUMERIC) {
            return Optional.of(PlotExclusionReason.NON_NUMERIC_VALUE);
        }
        if (numericValue.isEmpty()) {
            return Optional.of(PlotExclusionReason.INVALID_NUMERIC_VALUE);
        }
        if (!BiomarkerUnitResolver.hasText(measurement.result().unit())) {
            return Optional.of(PlotExclusionReason.MISSING_UNIT);
        }
        if (unit.isEmpty()) {
            return Optional.of(PlotExclusionReason.UNSUPPORTED_UNIT);
        }
        return Optional.empty();
    }
}
