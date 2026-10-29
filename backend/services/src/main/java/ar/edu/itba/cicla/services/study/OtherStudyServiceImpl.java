package ar.edu.itba.cicla.services.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.services.analysis.PdfDocumentValidator;
import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.stereotype.Service;

@Service
public class OtherStudyServiceImpl implements OtherStudyService {
    private final OtherStudyDao dao;
    private final Clock clock;

    public OtherStudyServiceImpl(OtherStudyDao dao, Clock clock) {
        this.dao = dao;
        this.clock = clock;
    }

    @Override
    public OtherStudy upload(long patientId, UUID idempotencyKey, NewAnalysisDocument document,
                             LocalDate studyDate, StudyCategory category) {
        if (patientId <= 0) throw new IllegalArgumentException("patientId must be positive");
        if (idempotencyKey == null) throw new IllegalArgumentException("idempotencyKey is required");
        if (document == null) throw new IllegalArgumentException("document is required");
        if (document.fileName().isBlank()
                || document.fileName().length() > ValidationLimits.DOCUMENT_FILE_NAME_MAX_LENGTH) {
            throw new IllegalArgumentException("document fileName must have between 1 and 255 characters");
        }
        validateMetadata(studyDate, category);
        PdfDocumentValidator.validate(document);
        var previous = dao.findByIdempotencyKey(patientId, idempotencyKey);
        if (previous.isPresent()) return retried(patientId, idempotencyKey, previous.get(), document, studyDate, category);
        try {
            return dao.create(patientId, new NewOtherStudy(idempotencyKey, document, studyDate, category));
        } catch (DuplicateIdempotencyKeyException exception) {
            // La transacción del DAO ya revirtió el documento de la carga concurrente.
            var concurrent = dao.findByIdempotencyKey(patientId, idempotencyKey).orElseThrow(() -> exception);
            return retried(patientId, idempotencyKey, concurrent, document, studyDate, category);
        }
    }

    @Override
    public boolean deleteById(long patientId, long studyId) {
        if (patientId <= 0 || studyId <= 0) throw new IllegalArgumentException("Ids must be positive");
        return dao.deleteById(patientId, studyId);
    }

    @Override
    public List<OtherStudy> findByPatientId(long patientId) {
        if (patientId <= 0) throw new IllegalArgumentException("patientId must be positive");
        return dao.findByPatientId(patientId);
    }

    @Override
    public Optional<AnalysisDocument> findDocumentByStudyId(long patientId, long studyId) {
        if (patientId <= 0 || studyId <= 0) throw new IllegalArgumentException("Ids must be positive");
        return dao.findDocumentByStudyId(patientId, studyId);
    }

    @Override
    public Optional<OtherStudy> update(long patientId, long studyId, String name,
                                       LocalDate studyDate, StudyCategory category) {
        if (patientId <= 0 || studyId <= 0) throw new IllegalArgumentException("Ids must be positive");
        if (name == null || name.strip().isEmpty()
                || name.strip().length() > ValidationLimits.STUDY_NAME_MAX_LENGTH) {
            throw new IllegalArgumentException("name must have between 1 and 255 characters");
        }
        validateMetadata(studyDate, category);
        return dao.update(patientId, studyId, name.strip(), studyDate, category);
    }

    private void validateMetadata(LocalDate studyDate, StudyCategory category) {
        if (studyDate == null || studyDate.isAfter(LocalDate.now(clock))) {
            throw new IllegalArgumentException("studyDate is required and must not be in the future");
        }
        if (category == null) throw new IllegalArgumentException("category is required");
    }

    private OtherStudy retried(long patientId, UUID key, OtherStudy previous, NewAnalysisDocument document,
                               LocalDate studyDate, StudyCategory category) {
        if (!previous.document().sha256().equals(document.sha256())
                || !dao.matchesUploadMetadata(patientId, key, studyDate, category)) {
            throw new IdempotencyKeyReusedException();
        }
        return previous;
    }
}
