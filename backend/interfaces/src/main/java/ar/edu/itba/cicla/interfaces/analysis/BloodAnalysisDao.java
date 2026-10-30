package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ConfirmedAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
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
                                          long expectedVersion,
                                          LocalDate analysisDate, List<NewAnalysisResult> results,
                                          List<ExtractionIssue> extractionIssues);
    Optional<BloodAnalysis> confirmPending(long patientId, long analysisId,
                                           long expectedVersion,
                                           LocalDate analysisDate, List<NewAnalysisResult> results);

    /**
     * Reemplaza los datos estructurados de un análisis confirmado sin modificar su documento.
     * Un resultado con {@code id} conserva esa identidad; uno sin {@code id} se inserta y las filas
     * existentes omitidas se eliminan. Las asociaciones se reinician para que el servicio las recalcule.
     */
    Optional<BloodAnalysis> updateConfirmed(long patientId, long analysisId,
                                            long expectedVersion,
                                            LocalDate analysisDate,
                                            List<ConfirmedAnalysisResultUpdate> results);

    /**
     * Elimina el análisis perteneciente a la paciente junto con su documento original. Las filas
     * dependientes, incluidos resultados, advertencias y candidatos de biomarcadores, se eliminan
     * mediante las restricciones en cascada de la base.
     *
     * @return {@code true} si se eliminó el análisis; {@code false} si no existe para esa paciente.
     */
    boolean deleteById(long patientId, long analysisId);

    /** Carga relaciones por lote, conserva su orden y no incluye el contenido binario del PDF. */
    List<BloodAnalysis> findPendingByPatientId(long patientId);
    /** Carga relaciones por lote, conserva su orden y no incluye el contenido binario del PDF. */
    List<BloodAnalysis> findConfirmedByPatientId(long patientId);
    /** Filtra fechas antes de hidratar relaciones. Ignora categorías: también alimenta biomarcadores. */
    List<BloodAnalysis> findConfirmedForHistory(long patientId, MedicalHistoryQuery query);
    /** Only MATCHED measurement projections required by canonical summaries, in date/analysis/position order. */
    List<BiomarkerMeasurement> findHistoryMeasurements(long patientId, MedicalHistoryQuery query);

    /**
     * Devuelve las mediciones confirmadas asociadas inequívocamente al biomarcador para la paciente.
     * El orden es cronológico ascendente y estable: fecha, análisis y resultado; las fechas ausentes
     * se ubican al final.
     */
    List<BiomarkerMeasurement> findMeasurementsByBiomarkerCode(long patientId, String biomarkerCode);

    Optional<BloodAnalysis> findById(long patientId, long analysisId);
    Optional<BloodAnalysis> findByIdempotencyKey(long patientId, UUID idempotencyKey);
    Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId);
}
