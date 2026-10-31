package ar.edu.itba.cicla.interfaces.study;

import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface OtherStudyService {
    /** Valida y guarda el PDF sin extraer ni interpretar su contenido. */
    OtherStudy upload(long patientId, UUID idempotencyKey, NewAnalysisDocument document,
                      LocalDate studyDate, StudyCategory category);
    /** Elimina el estudio y su PDF original únicamente si pertenecen a la paciente. */
    boolean deleteById(long patientId, long studyId);
    List<OtherStudy> findByPatientId(long patientId);
    /** Recupera el estudio únicamente si pertenece a la paciente. */
    Optional<OtherStudy> findById(long patientId, long studyId);
    Optional<AnalysisDocument> findDocumentByStudyId(long patientId, long studyId);
    /** Corrige nombre, fecha y categoría sin modificar el PDF original. */
    Optional<OtherStudy> update(long patientId, long studyId, String name, LocalDate studyDate, StudyCategory category);
}
