package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import java.time.LocalDate;
import java.util.HashSet;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

@Service
public class BloodAnalysisServiceImpl implements BloodAnalysisService {
    private static final Logger LOGGER = LoggerFactory.getLogger(BloodAnalysisServiceImpl.class);
    private static final int MAX_FILE_NAME_LENGTH = 255;

    private final BloodAnalysisDao dao;
    private final LabReportExtractor extractor;

    public BloodAnalysisServiceImpl(BloodAnalysisDao dao, LabReportExtractor extractor) {
        this.dao = dao;
        this.extractor = extractor;
    }

    // La clave se consulta antes de extraer para que un reintento no vuelva a procesar el PDF.
    @Override
    public BloodAnalysis upload(long patientId, UUID idempotencyKey, NewAnalysisDocument document) {
        if (idempotencyKey == null) throw new IllegalArgumentException("idempotencyKey is required");
        if (document == null) throw new IllegalArgumentException("document is required");
        requirePositive(patientId, "patientId");
        validateDocument(document);

        Optional<BloodAnalysis> previous = previousUpload(patientId, idempotencyKey, document);
        if (previous.isPresent()) return previous.get();
        ExtractedAnalysis extraction = extract(document);
        return insert(patientId, new NewBloodAnalysis(idempotencyKey, document, extraction.analysisDate(),
                extraction.status(), extraction.results(), extraction.issues()));
    }

    @Override
    public BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis) {
        requirePositive(patientId, "patientId");
        if (analysis == null) throw new IllegalArgumentException("analysis is required");
        validateDocument(analysis.document());
        validateResultPositions(analysis.results());

        Optional<BloodAnalysis> previous = previousUpload(patientId, analysis.idempotencyKey(), analysis.document());
        return previous.orElseGet(() -> insert(patientId, analysis));
    }

    private static void validateDocument(NewAnalysisDocument document) {
        String fileName = document.fileName();
        if (fileName.isBlank() || fileName.length() > MAX_FILE_NAME_LENGTH) {
            throw new IllegalArgumentException("document fileName must have between 1 and 255 characters");
        }
        PdfDocumentValidator.validate(document);
    }

    private Optional<BloodAnalysis> previousUpload(long patientId, UUID idempotencyKey,
                                                   NewAnalysisDocument document) {
        return dao.findByIdempotencyKey(patientId, idempotencyKey)
                .map(previous -> retried(previous, document.sha256()));
    }

    // Una extracción que falla no rechaza el documento: la paciente completa los datos en la revisión.
    private ExtractedAnalysis extract(NewAnalysisDocument document) {
        try {
            ExtractedAnalysis extraction = extractor.extract(document.content());
            validateResultPositions(extraction.results());
            return extraction;
        } catch (RuntimeException exception) {
            // Solo el tipo de error: el mensaje podría incluir texto del informe, que es un dato de salud.
            LOGGER.warn("Blood analysis extraction failed: {}", exception.getClass().getName());
            return ExtractedAnalysis.failed();
        }
    }

    private BloodAnalysis insert(long patientId, NewBloodAnalysis analysis) {
        try {
            return dao.createPending(patientId, analysis);
        } catch (DuplicateIdempotencyKeyException exception) {
            // Otra solicitud con la misma clave se creó entre la búsqueda y la inserción.
            BloodAnalysis concurrent = dao.findByIdempotencyKey(patientId, analysis.idempotencyKey())
                    .orElseThrow(() -> exception);
            return retried(concurrent, analysis.document().sha256());
        }
    }

    @Override
    public Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                                 LocalDate analysisDate,
                                                 List<NewAnalysisResult> results) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        if (results == null) throw new IllegalArgumentException("results are required");
        validateResultPositions(results);

        Optional<BloodAnalysis> current = dao.findById(patientId, analysisId);
        if (current.isEmpty()) return Optional.empty();
        if (current.orElseThrow().status() != AnalysisStatus.PENDING_REVIEW) {
            throw new IllegalStateException("Only pending analyses can be updated");
        }

        Optional<BloodAnalysis> updated = dao.updatePending(
                patientId, analysisId, analysisDate, List.copyOf(results));
        if (updated.isEmpty()) {
            throw new IllegalStateException("Analysis is no longer pending");
        }
        return updated;
    }

    @Override
    public Optional<BloodAnalysis> confirm(long patientId, long analysisId,
                                           LocalDate analysisDate,
                                           List<NewAnalysisResult> results) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        validateConfirmation(analysisDate, results);
        List<NewAnalysisResult> finalResults = List.copyOf(results);

        Optional<BloodAnalysis> current = dao.findById(patientId, analysisId);
        if (current.isEmpty()) return Optional.empty();
        if (current.orElseThrow().status() == AnalysisStatus.CONFIRMED) {
            return Optional.of(idempotentConfirmation(current.orElseThrow(), analysisDate, finalResults));
        }

        Optional<BloodAnalysis> confirmed = dao.confirmPending(
                patientId, analysisId, analysisDate, finalResults);
        if (confirmed.isPresent()) return confirmed;

        // Otra solicitud pudo confirmar el análisis entre la lectura y la actualización.
        BloodAnalysis concurrent = dao.findById(patientId, analysisId)
                .orElseThrow(() -> new IllegalStateException("Analysis is no longer available"));
        return Optional.of(idempotentConfirmation(concurrent, analysisDate, finalResults));
    }

    @Override
    public List<BloodAnalysis> listPending(long patientId) {
        requirePositive(patientId, "patientId");
        return List.copyOf(dao.findPendingByPatientId(patientId));
    }

    @Override
    public List<BloodAnalysis> listConfirmed(long patientId) {
        requirePositive(patientId, "patientId");
        return List.copyOf(dao.findConfirmedByPatientId(patientId));
    }

    @Override
    public Optional<BloodAnalysis> findById(long patientId, long analysisId) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        return dao.findById(patientId, analysisId);
    }

    @Override
    public Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        return dao.findDocumentByAnalysisId(patientId, analysisId);
    }

    /** Un reintento con la misma clave solo es válido si envía el mismo documento. */
    private static BloodAnalysis retried(BloodAnalysis previous, String sha256) {
        if (!previous.document().sha256().equals(sha256)) throw new IdempotencyKeyReusedException();
        return previous;
    }

    private static void validateResultPositions(List<NewAnalysisResult> results) {
        Set<Integer> positions = new HashSet<>();
        boolean allUnique = results.stream()
                .allMatch(result -> result != null && positions.add(result.position()));
        if (!allUnique) throw new IllegalArgumentException("result positions must be unique");
    }

    private static void validateConfirmation(LocalDate analysisDate, List<NewAnalysisResult> results) {
        if (analysisDate == null) throw new IllegalArgumentException("analysisDate is required");
        if (results == null || results.isEmpty()) {
            throw new IllegalArgumentException("at least one result is required");
        }
        validateResultPositions(results);
        boolean complete = results.stream().allMatch(result -> hasText(result.originalName())
                && hasText(result.value()));
        if (!complete) throw new IllegalArgumentException("result name and value are required");
    }

    private static BloodAnalysis idempotentConfirmation(BloodAnalysis analysis, LocalDate analysisDate,
                                                         List<NewAnalysisResult> results) {
        if (analysis.status() != AnalysisStatus.CONFIRMED
                || !Objects.equals(analysis.analysisDate(), analysisDate)
                || !sameResults(analysis.results(), results)) {
            throw new IllegalStateException("Analysis was already confirmed with different data");
        }
        return analysis;
    }

    private static boolean sameResults(List<AnalysisResult> persisted, List<NewAnalysisResult> requested) {
        if (persisted.size() != requested.size()) return false;
        for (int index = 0; index < persisted.size(); index++) {
            AnalysisResult actual = persisted.get(index);
            NewAnalysisResult expected = requested.get(index);
            if (actual.position() != expected.position()
                    || !Objects.equals(actual.originalName(), expected.originalName())
                    || !Objects.equals(actual.value(), expected.value())
                    || actual.valueType() != expected.valueType()
                    || !Objects.equals(actual.unit(), expected.unit())
                    || !Objects.equals(actual.referenceRange(), expected.referenceRange())
                    || actual.classification() != expected.classification()) {
                return false;
            }
        }
        return true;
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    private static void requirePositive(long id, String field) {
        if (id <= 0) throw new IllegalArgumentException(field + " must be positive");
    }
}
