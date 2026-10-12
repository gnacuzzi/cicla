package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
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
import org.springframework.stereotype.Service;

@Service
public class BloodAnalysisServiceImpl implements BloodAnalysisService {
    private static final int MAX_FILE_NAME_LENGTH = 255;

    private final BloodAnalysisDao dao;

    public BloodAnalysisServiceImpl(BloodAnalysisDao dao) {
        this.dao = dao;
    }

    // queda sin resultados para que la paciente los cargue manualmente.
    @Override
    public BloodAnalysis upload(long patientId, UUID idempotencyKey, NewAnalysisDocument document) {
        if (idempotencyKey == null) throw new IllegalArgumentException("idempotencyKey is required");
        if (document == null) throw new IllegalArgumentException("document is required");
        return createPending(patientId,
                new NewBloodAnalysis(idempotencyKey, document, null, ExtractionStatus.FAILED, List.of()));
    }

    @Override
    public BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis) {
        requirePositive(patientId, "patientId");
        if (analysis == null) throw new IllegalArgumentException("analysis is required");
        String fileName = analysis.document().fileName();
        if (fileName.isBlank() || fileName.length() > MAX_FILE_NAME_LENGTH) {
            throw new IllegalArgumentException("document fileName must have between 1 and 255 characters");
        }
        PdfDocumentValidator.validate(analysis.document());
        validateResultPositions(analysis.results());

        String sha256 = analysis.document().sha256();
        Optional<BloodAnalysis> previous = dao.findByIdempotencyKey(patientId, analysis.idempotencyKey());
        if (previous.isPresent()) return retried(previous.get(), sha256);
        try {
            return dao.createPending(patientId, analysis);
        } catch (DuplicateIdempotencyKeyException exception) {
            // Otra solicitud con la misma clave se creó entre la búsqueda y la inserción.
            BloodAnalysis concurrent = dao.findByIdempotencyKey(patientId, analysis.idempotencyKey())
                    .orElseThrow(() -> exception);
            return retried(concurrent, sha256);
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
