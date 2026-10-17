package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerEvolution;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import java.time.LocalDate;
import java.util.List;

public record BiomarkerEvolutionResponse(BiomarkerResponse biomarker, String order,
                                         List<MeasurementResponse> measurements) {
    static BiomarkerEvolutionResponse from(BiomarkerEvolution evolution) {
        return new BiomarkerEvolutionResponse(BiomarkerResponse.from(evolution.biomarker()), "ASC",
                evolution.measurements().stream().map(MeasurementResponse::from).toList());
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
                                      String originalName, String value, String valueType, String unit,
                                      ReferenceRangeResponse referenceRange, DocumentResponse document) {
        static MeasurementResponse from(BiomarkerMeasurement measurement) {
            return new MeasurementResponse(measurement.result().id(), measurement.result().analysisId(),
                    measurement.analysisDate(), measurement.result().originalName(),
                    measurement.result().value(), measurement.result().valueType().name(),
                    measurement.result().unit(), ReferenceRangeResponse.from(measurement.result().referenceRange()),
                    new DocumentResponse(measurement.document().id(), measurement.document().fileName()));
        }
    }

    public record DocumentResponse(long id, String fileName) {}
}
