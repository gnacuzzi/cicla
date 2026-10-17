package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.BiomarkerService;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerEvolution;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import ar.edu.itba.cicla.model.analysis.MeasurementPlot;
import ar.edu.itba.cicla.model.analysis.PlotExclusionReason;
import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;
import org.springframework.stereotype.Service;

@Service
public class BiomarkerServiceImpl implements BiomarkerService {
    private static final int MAX_BIOMARKER_CODE_LENGTH = 80;

    private final BloodAnalysisDao analysisDao;
    private final BiomarkerCatalogDao catalogDao;

    public BiomarkerServiceImpl(BloodAnalysisDao analysisDao, BiomarkerCatalogDao catalogDao) {
        this.analysisDao = analysisDao;
        this.catalogDao = catalogDao;
    }

    @Override
    public Optional<BiomarkerEvolution> findEvolution(long patientId, String biomarkerCode) {
        requirePositive(patientId, "patientId");
        validateBiomarkerCode(biomarkerCode);

        Optional<BiomarkerDefinition> biomarker = catalogDao.findByCode(biomarkerCode)
                .filter(BiomarkerDefinition::active);
        if (biomarker.isEmpty()) return Optional.empty();

        BiomarkerDefinition definition = biomarker.orElseThrow();
        List<BiomarkerMeasurement> measurements = analysisDao
                .findMeasurementsByBiomarkerCode(patientId, biomarkerCode).stream()
                .map(measurement -> evaluateComparability(definition, measurement))
                .toList();
        return Optional.of(new BiomarkerEvolution(definition, measurements));
    }

    private static BiomarkerMeasurement evaluateComparability(BiomarkerDefinition biomarker,
                                                               BiomarkerMeasurement measurement) {
        var result = measurement.result();
        Optional<BigDecimal> numericValue = result.valueType() == AnalysisValueType.NUMERIC
                ? LaboratoryNumberParser.parse(result.value())
                : Optional.empty();
        Optional<BiomarkerUnit> unit = BiomarkerUnitResolver.resolve(biomarker, result.unit());

        MeasurementPlot plot = exclusionReason(measurement, numericValue, unit)
                .map(MeasurementPlot::ineligible)
                .orElseGet(() -> MeasurementPlot.eligible(biomarker.code() + "|" + unit.orElseThrow().unitKey()));

        return new BiomarkerMeasurement(measurement.analysisDate(), result, measurement.document(),
                numericValue.orElse(null), unit.map(BiomarkerUnit::normalizedUnit).orElse(null), plot);
    }

    private static Optional<PlotExclusionReason> exclusionReason(BiomarkerMeasurement measurement,
                                                                  Optional<BigDecimal> numericValue,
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

    private static void validateBiomarkerCode(String biomarkerCode) {
        if (biomarkerCode == null || biomarkerCode.isBlank()
                || biomarkerCode.length() > MAX_BIOMARKER_CODE_LENGTH) {
            throw new IllegalArgumentException("biomarkerCode must have between 1 and 80 characters");
        }
    }

    private static void requirePositive(long id, String field) {
        if (id <= 0) throw new IllegalArgumentException(field + " must be positive");
    }
}
