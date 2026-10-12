package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import java.util.Optional;

public interface BloodAnalysisService {
    BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis);
    Optional<BloodAnalysis> findById(long patientId, long analysisId);
    Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId);
}
