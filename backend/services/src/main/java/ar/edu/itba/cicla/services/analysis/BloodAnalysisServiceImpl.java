package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import java.util.HashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import org.springframework.stereotype.Service;

@Service
public class BloodAnalysisServiceImpl implements BloodAnalysisService {
    private static final String PDF_CONTENT_TYPE = "application/pdf";
    private static final int MAX_DOCUMENT_SIZE_BYTES = 10 * 1024 * 1024;

    private final BloodAnalysisDao dao;

    public BloodAnalysisServiceImpl(BloodAnalysisDao dao) {
        this.dao = dao;
    }

    @Override
    public BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis) {
        requirePositive(patientId, "patientId");
        if (analysis == null) throw new IllegalArgumentException("analysis is required");
        validateDocument(analysis.document());
        validateResultPositions(analysis);
        return dao.createPending(patientId, analysis);
    }

    @Override
    public List<BloodAnalysis> listConfirmed(long patientId) {
        requirePositive(patientId, "patientId");
        return List.copyOf(dao.findConfirmedByPatientId(patientId));
    }

    @Override
    public Optional<BloodAnalysis> findById(long patientId, long analysisId) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        return dao.findById(patientId, analysisId);
    }

    @Override
    public Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        return dao.findDocumentByAnalysisId(patientId, analysisId);
    }

    private static void validateDocument(NewAnalysisDocument document) {
        if (document.fileName().isBlank()) {
            throw new IllegalArgumentException("document fileName is required");
        }
        if (!PDF_CONTENT_TYPE.equalsIgnoreCase(document.contentType())) {
            throw new IllegalArgumentException("document contentType must be application/pdf");
        }
        int size = document.content().length;
        if (size == 0 || size > MAX_DOCUMENT_SIZE_BYTES) {
            throw new IllegalArgumentException("document size must be between 1 byte and 10 MiB");
        }
    }

    private static void validateResultPositions(NewBloodAnalysis analysis) {
        Set<Integer> positions = new HashSet<>();
        boolean allUnique = analysis.results().stream()
                .allMatch(result -> positions.add(result.position()));
        if (!allUnique) throw new IllegalArgumentException("result positions must be unique");
    }

    private static void requirePositive(long id, String field) {
        if (id <= 0) throw new IllegalArgumentException(field + " must be positive");
    }
}
