package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.BiomarkerService;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerEvolution;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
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
                .map(measurement -> BiomarkerMeasurementEvaluator.evaluate(definition, measurement))
                .toList();
        return Optional.of(new BiomarkerEvolution(definition, measurements));
    }

    @Override
    public Optional<BiomarkerEvolution> findEvolution(long patientId, String code,
            ar.edu.itba.cicla.model.history.MedicalHistoryQuery query) {
        requirePositive(patientId, "patientId");
        validateBiomarkerCode(code);
        return catalogDao.findByCode(code).filter(BiomarkerDefinition::active).map(definition ->
                new BiomarkerEvolution(definition, analysisDao.findMeasurementsByBiomarkerCode(patientId, code).stream()
                        .filter(m -> query.includes(m.analysisDate()))
                        .map(m -> BiomarkerMeasurementEvaluator.evaluate(definition, m)).toList()));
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
