package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface BloodAnalysisDao {
    /**
     * @throws ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException si la paciente ya
     *         creó un análisis con la misma clave; en ese caso no se persiste nada.
     */
    BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis);
    Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                          LocalDate analysisDate, List<NewAnalysisResult> results,
                                          List<ExtractionIssue> extractionIssues);
    Optional<BloodAnalysis> confirmPending(long patientId, long analysisId,
                                           LocalDate analysisDate, List<NewAnalysisResult> results);
    List<BloodAnalysis> findPendingByPatientId(long patientId);
    List<BloodAnalysis> findConfirmedByPatientId(long patientId);
    Optional<BloodAnalysis> findById(long patientId, long analysisId);
    Optional<BloodAnalysis> findByIdempotencyKey(long patientId, UUID idempotencyKey);
    Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId);
}
