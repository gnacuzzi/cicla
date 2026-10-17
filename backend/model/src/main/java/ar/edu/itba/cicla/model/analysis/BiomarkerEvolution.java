package ar.edu.itba.cicla.model.analysis;

import java.util.List;
import java.util.Objects;

/** Evolución longitudinal de un biomarcador para una paciente. */
public record BiomarkerEvolution(BiomarkerDefinition biomarker,
                                 List<BiomarkerMeasurement> measurements) {
    public BiomarkerEvolution {
        Objects.requireNonNull(biomarker, "biomarker");
        measurements = List.copyOf(Objects.requireNonNull(measurements, "measurements"));
    }
}
