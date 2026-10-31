package ar.edu.itba.cicla.services.study;

import ar.edu.itba.cicla.interfaces.analysis.PdfDocumentProcessor;
import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import ar.edu.itba.cicla.services.analysis.PdfDocumentValidator;
import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

@Service
public class OtherStudyServiceImpl implements OtherStudyService {
    private final OtherStudyDao dao;
    private final Clock clock;
    private final PdfDocumentProcessor processor;
    private final TransactionTemplate transactions;

    public OtherStudyServiceImpl(OtherStudyDao dao, Clock clock,
                                 PdfDocumentProcessor processor, PlatformTransactionManager transactionManager) {
        this.dao = dao;
        this.clock = clock;
        this.processor = processor;
        this.transactions = new TransactionTemplate(transactionManager);
    }

    @Override
    @Transactional(propagation = Propagation.NEVER)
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
        PdfDocumentValidator.validateHeaders(document);
        var existing = dao.findByIdempotencyKey(patientId, idempotencyKey);
        if (existing.isPresent()) {
            // La lectura inicial es solo una pista: un borrado puede haber liberado la clave.
            var recovered = transactions.execute(status -> {
                dao.lockPatient(patientId);
                return dao.findByIdempotencyKey(patientId, idempotencyKey)
                        .map(previous -> retried(patientId, idempotencyKey, previous, document, studyDate, category))
                        .orElse(null);
            });
            if (recovered != null) return recovered;
        }
        processor.process(document, false);
        return transactions.execute(status -> {
            // Serializa reintentos y elección del nombre con creaciones, ediciones y borrados.
            dao.lockPatient(patientId);
            var previous = dao.findByIdempotencyKey(patientId, idempotencyKey);
            if (previous.isPresent()) return retried(patientId, idempotencyKey, previous.get(), document, studyDate, category);
            String name = StudyNamePolicy.availableInitialName(document.fileName(),
                    candidate -> dao.nameExists(patientId, candidate, 0L));
            return dao.create(patientId, new NewOtherStudy(idempotencyKey, document, studyDate, category), name);
        });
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
    public Optional<OtherStudy> findById(long patientId, long studyId) {
        if (patientId <= 0 || studyId <= 0) throw new IllegalArgumentException("Ids must be positive");
        return dao.findById(patientId, studyId);
    }

    @Override
    public Optional<AnalysisDocument> findDocumentByStudyId(long patientId, long studyId) {
        if (patientId <= 0 || studyId <= 0) throw new IllegalArgumentException("Ids must be positive");
        return dao.findDocumentByStudyId(patientId, studyId);
    }

    @Override
    @Transactional
    public Optional<OtherStudy> update(long patientId, long studyId, String name,
                                       LocalDate studyDate, StudyCategory category) {
        if (patientId <= 0 || studyId <= 0) throw new IllegalArgumentException("Ids must be positive");
        if (name == null || name.strip().isEmpty()
                || name.strip().length() > ValidationLimits.STUDY_NAME_MAX_LENGTH) {
            throw new IllegalArgumentException("name must have between 1 and 255 characters");
        }
        validateMetadata(studyDate, category);
        dao.lockPatient(patientId);
        if (dao.findById(patientId, studyId).isEmpty()) return Optional.empty();
        if (dao.nameExists(patientId, name.strip(), studyId)) throw new DuplicateStudyNameException();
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
