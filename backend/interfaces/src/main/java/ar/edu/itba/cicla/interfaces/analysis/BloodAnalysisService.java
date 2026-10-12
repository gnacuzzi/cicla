package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import java.util.List;
import java.util.Optional;

public interface BloodAnalysisService {
    BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis);
    List<BloodAnalysis> listConfirmed(long patientId);
    Optional<BloodAnalysis> findById(long patientId, long analysisId);
    Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId);
}
