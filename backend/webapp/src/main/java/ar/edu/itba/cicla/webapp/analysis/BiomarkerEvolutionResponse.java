package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerEvolution;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.MeasurementPlot;
import ar.edu.itba.cicla.model.analysis.PlotEligibility;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

public record BiomarkerEvolutionResponse(BiomarkerResponse biomarker, String order,
                                         List<MeasurementResponse> measurements,
                                         List<SeriesResponse> series) {
    static BiomarkerEvolutionResponse from(BiomarkerEvolution evolution) {
        return new BiomarkerEvolutionResponse(BiomarkerResponse.from(evolution.biomarker()), "ASC",
                evolution.measurements().stream().map(MeasurementResponse::from).toList(),
                seriesFrom(evolution.measurements()));
    }

    private static List<SeriesResponse> seriesFrom(List<BiomarkerMeasurement> measurements) {
        Map<String, List<BiomarkerMeasurement>> measurementsBySeries = measurements.stream()
                .filter(measurement -> measurement.plot().eligibility() == PlotEligibility.ELIGIBLE)
                .collect(Collectors.groupingBy(measurement -> measurement.plot().seriesKey()));
        return measurementsBySeries.entrySet().stream()
                .map(entry -> SeriesResponse.from(entry.getKey(), entry.getValue()))
                .sorted(Comparator.comparing(SeriesResponse::unit).thenComparing(SeriesResponse::key))
                .toList();
    }

    public record BiomarkerResponse(String code, String displayName, TerminologyResponse terminology) {
        static BiomarkerResponse from(BiomarkerDefinition biomarker) {
            return new BiomarkerResponse(biomarker.code(), biomarker.displayName(),
                    new TerminologyResponse(biomarker.terminologySystem(), biomarker.loincCode(),
                            biomarker.loincName(), biomarker.loincVersion()));
        }
    }

    public record TerminologyResponse(String system, String code, String display, String version) {}

    public record MeasurementResponse(long resultId, long analysisId, LocalDate analysisDate,
                                      String originalName, String value, BigDecimal numericValue,
                                      String valueType, String unit, String normalizedUnit,
                                      ReferenceRangeResponse referenceRange, String classification,
                                      String classificationReason, DocumentResponse document,
                                      PlotResponse plot, LinksResponse links) {
        static MeasurementResponse from(BiomarkerMeasurement measurement) {
            return new MeasurementResponse(measurement.result().id(), measurement.result().analysisId(),
                    measurement.analysisDate(), measurement.result().originalName(),
                    measurement.result().value(), measurement.numericValue(),
                    measurement.result().valueType().name(), measurement.result().unit(),
                    measurement.normalizedUnit(),
                    ReferenceRangeResponse.from(measurement.result().referenceRange()),
                    measurement.result().classification().name(),
                    measurement.result().classificationReason().name(),
                    new DocumentResponse(measurement.document().id(), measurement.document().fileName()),
                    PlotResponse.from(measurement.plot()), LinksResponse.from(measurement.result().analysisId()));
        }
    }

    public record DocumentResponse(long id, String fileName) {}

    public record PlotResponse(String eligibility, String seriesKey, String exclusionReason) {
        static PlotResponse from(MeasurementPlot plot) {
            return new PlotResponse(plot.eligibility().name(), plot.seriesKey(),
                    plot.exclusionReason() == null ? null : plot.exclusionReason().name());
        }
    }

    public record LinksResponse(String analysis, String document) {
        static LinksResponse from(long analysisId) {
            String analysis = "/api/analyses/" + analysisId;
            return new LinksResponse(analysis, analysis + "/document");
        }
    }

    public record SeriesResponse(String key, String unit, List<PointResponse> points) {
        static SeriesResponse from(String key, List<BiomarkerMeasurement> measurements) {
            return new SeriesResponse(key, measurements.getFirst().normalizedUnit(),
                    measurements.stream().map(PointResponse::from).toList());
        }
    }

    public record PointResponse(long resultId, long analysisId, LocalDate analysisDate,
                                BigDecimal numericValue, String classification,
                                String classificationReason) {
        static PointResponse from(BiomarkerMeasurement measurement) {
            return new PointResponse(measurement.result().id(), measurement.result().analysisId(),
                    measurement.analysisDate(), measurement.numericValue(),
                    measurement.result().classification().name(),
                    measurement.result().classificationReason().name());
        }
    }
}
