package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface BloodAnalysisService {
    /** Valida y almacena el PDF de la paciente y crea un análisis pendiente de revisión. */
    BloodAnalysis upload(long patientId, UUID idempotencyKey, NewAnalysisDocument document);
    BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis);
    Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                          LocalDate analysisDate, List<PendingAnalysisResultUpdate> results);

    /** Modifica un análisis confirmado y recalcula clasificación, asociación y datos derivados. */
    Optional<BloodAnalysis> updateConfirmed(long patientId, long analysisId,
                                            LocalDate analysisDate, List<PendingAnalysisResultUpdate> results);
    Optional<BloodAnalysis> confirm(long patientId, long analysisId,
                                    LocalDate analysisDate, List<NewAnalysisResult> results);
    List<BloodAnalysis> listPending(long patientId);
    List<BloodAnalysis> listConfirmed(long patientId);
    Optional<BloodAnalysis> findById(long patientId, long analysisId);
    Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId);

    /** Elimina el análisis y su documento si pertenecen a la paciente indicada. */
    boolean deleteById(long patientId, long analysisId);
}
