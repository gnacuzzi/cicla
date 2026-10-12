package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface BloodAnalysisService {
    BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis);
    Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                          LocalDate analysisDate, List<NewAnalysisResult> results);
    Optional<BloodAnalysis> findById(long patientId, long analysisId);
    Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId);
}
