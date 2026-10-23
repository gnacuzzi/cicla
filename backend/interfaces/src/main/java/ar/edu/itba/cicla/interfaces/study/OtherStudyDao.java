package ar.edu.itba.cicla.interfaces.study;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface OtherStudyDao {
    /**
     * Guarda el PDF original y el estudio en una misma transacción. El nombre inicial
     * coincide exactamente con el del archivo.
     * @throws ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException
     *         si la paciente ya utilizó la clave; no se persiste ningún documento nuevo.
     */
    OtherStudy create(long patientId, NewOtherStudy study);
    Optional<OtherStudy> findById(long patientId, long studyId);
    Optional<OtherStudy> findByIdempotencyKey(long patientId, UUID idempotencyKey);
    List<OtherStudy> findByPatientId(long patientId);
    Optional<AnalysisDocument> findDocumentByStudyId(long patientId, long studyId);
}
