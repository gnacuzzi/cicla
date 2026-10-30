package ar.edu.itba.cicla.interfaces.study;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface OtherStudyDao {
    /**
     * Guarda el PDF original y el estudio en una misma transacción. El nombre inicial
     * coincide con el del archivo si está libre; si ya se usa, agrega un sufijo.
     * @throws ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException
     *         si la paciente ya utilizó la clave; no se persiste ningún documento nuevo.
     */
    OtherStudy create(long patientId, NewOtherStudy study);
    Optional<OtherStudy> findById(long patientId, long studyId);
    Optional<OtherStudy> findByIdempotencyKey(long patientId, UUID idempotencyKey);
    /** Elimina el estudio y su PDF original únicamente si pertenecen a la paciente. */
    boolean deleteById(long patientId, long studyId);
    List<OtherStudy> findByPatientId(long patientId);
    /** Fechas/categorías filtradas en SQL; desconocidos solo sin su filtro, fecha DESC/ID DESC. */
    List<OtherStudy> findForHistory(long patientId, MedicalHistoryQuery query);
    Optional<AnalysisDocument> findDocumentByStudyId(long patientId, long studyId);
    /** Modifica únicamente los datos visibles; conserva documento e identidad de la carga. */
    Optional<OtherStudy> update(long patientId, long studyId, String name, LocalDate studyDate, StudyCategory category);
    /** Compara con la fecha y categoría originales del envío, incluso después de una edición. */
    boolean matchesUploadMetadata(long patientId, UUID idempotencyKey, LocalDate studyDate, StudyCategory category);
}
