package ar.edu.itba.cicla.services.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.services.analysis.PdfDocumentValidator;
import java.util.UUID;
import java.util.List;
import java.util.Optional;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import org.springframework.stereotype.Service;

@Service
public class OtherStudyServiceImpl implements OtherStudyService {
    private final OtherStudyDao dao;

    public OtherStudyServiceImpl(OtherStudyDao dao) {
        this.dao = dao;
    }

    @Override
    public OtherStudy upload(long patientId, UUID idempotencyKey, NewAnalysisDocument document) {
        if (patientId <= 0) throw new IllegalArgumentException("patientId must be positive");
        if (idempotencyKey == null) throw new IllegalArgumentException("idempotencyKey is required");
        if (document == null) throw new IllegalArgumentException("document is required");
        if (document.fileName().isBlank() || document.fileName().length() > 255) {
            throw new IllegalArgumentException("document fileName must have between 1 and 255 characters");
        }
        PdfDocumentValidator.validate(document);
        var previous = dao.findByIdempotencyKey(patientId, idempotencyKey);
        if (previous.isPresent()) return retried(previous.get(), document);
        try {
            return dao.create(patientId, new NewOtherStudy(idempotencyKey, document));
        } catch (DuplicateIdempotencyKeyException exception) {
            // La transacción del DAO ya revirtió el documento de la carga concurrente.
            var concurrent = dao.findByIdempotencyKey(patientId, idempotencyKey).orElseThrow(() -> exception);
            return retried(concurrent, document);
        }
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

    private static OtherStudy retried(OtherStudy previous, NewAnalysisDocument document) {
        if (!previous.document().sha256().equals(document.sha256())) throw new IdempotencyKeyReusedException();
        return previous;
    }
}
