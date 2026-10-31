package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ConfirmedAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.exception.BloodAnalysisValidationException;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.analysis.exception.StaleAnalysisVersionException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.time.Clock;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class BloodAnalysisServiceImpl implements BloodAnalysisService {
    private static final Logger LOGGER = LoggerFactory.getLogger(BloodAnalysisServiceImpl.class);
    private static final Pattern QUALITATIVE_RANGE = Pattern.compile(
            "negativ|positiv|reactiv|ausente|presente|detectable|indetectable|normal|deseable|indeterminad",
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);

    private final BloodAnalysisDao dao;
    private final LabReportExtractor extractor;
    private final BiomarkerMatcher biomarkerMatcher;
    private final BiomarkerCatalogDao biomarkerCatalog;
    private final Clock clock;
    private final PdfProcessingLimits pdfLimits;

    public BloodAnalysisServiceImpl(BloodAnalysisDao dao, LabReportExtractor extractor,
                                    BiomarkerMatcher biomarkerMatcher, BiomarkerCatalogDao biomarkerCatalog,
                                    Clock clock, PdfProcessingLimits pdfLimits) {
        this.dao = dao;
        this.extractor = extractor;
        this.biomarkerMatcher = biomarkerMatcher;
        this.biomarkerCatalog = biomarkerCatalog;
        this.clock = clock;
        this.pdfLimits = pdfLimits;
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

    private void validateDocument(NewAnalysisDocument document) {
        String fileName = document.fileName();
        if (fileName.isBlank() || fileName.length() > ValidationLimits.DOCUMENT_FILE_NAME_MAX_LENGTH) {
            throw new IllegalArgumentException("document fileName must have between 1 and 255 characters");
        }
        PdfDocumentValidator.validate(document, pdfLimits);
    }

    private Optional<BloodAnalysis> previousUpload(long patientId, UUID idempotencyKey,
                                                   NewAnalysisDocument document) {
        return dao.findByIdempotencyKey(patientId, idempotencyKey)
                .map(previous -> retried(previous, document.sha256()));
    }

    // Un fallo ordinario permite revisión manual; un rechazo de presupuesto no se guarda como borrador.
    private ExtractedAnalysis extract(NewAnalysisDocument document) {
        try {
            ExtractedAnalysis extraction = extractor.extract(document.content());
            validateResultPositions(extraction.results());
            return extraction;
        } catch (InvalidAnalysisDocumentException exception) {
            throw exception;
        } catch (RuntimeException exception) {
            // Solo el tipo de error: el mensaje podría incluir texto del informe, que es un dato de salud.
            LOGGER.warn("Blood analysis extraction failed: {}", exception.getClass().getName());
            return ExtractedAnalysis.failed();
        }
    }

    private BloodAnalysis insert(long patientId, NewBloodAnalysis analysis) {
        NewBloodAnalysis classified = classify(analysis);
        try {
            return dao.createPending(patientId, classified);
        } catch (DuplicateIdempotencyKeyException exception) {
            // Otra solicitud con la misma clave se creó entre la búsqueda y la inserción.
            BloodAnalysis concurrent = dao.findByIdempotencyKey(patientId, analysis.idempotencyKey())
                    .orElseThrow(() -> exception);
            return retried(concurrent, analysis.document().sha256());
        }
    }

    private static NewBloodAnalysis classify(NewBloodAnalysis analysis) {
        return new NewBloodAnalysis(analysis.idempotencyKey(), analysis.document(), analysis.analysisDate(),
                analysis.extractionStatus(), classify(analysis.results()), analysis.extractionIssues());
    }

    private static List<NewAnalysisResult> classify(List<NewAnalysisResult> results) {
        return results.stream()
                .map(BloodAnalysisServiceImpl::deriveReferenceRange)
                .map(ResultClassifier::classify)
                .toList();
    }

    private static NewAnalysisResult deriveReferenceRange(NewAnalysisResult result) {
        ReferenceRange range = result.referenceRange();
        ReferenceRange derived = range == null ? null : ReferenceRangeParser.parse(range.originalText());
        return new NewAnalysisResult(result.position(), result.originalName(), result.value(), result.valueType(),
                result.unit(), derived, result.classification(), result.classificationReason());
    }

    @Override
    @Transactional
    public Optional<BloodAnalysis> update(long patientId, long analysisId,
                                          long expectedVersion,
                                          LocalDate analysisDate,
                                          List<PendingAnalysisResultUpdate> results) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        requireExpectedVersion(expectedVersion);

        Optional<BloodAnalysis> current = dao.findById(patientId, analysisId);
        if (current.isEmpty()) return Optional.empty();
        requireCurrentVersion(current.orElseThrow(), expectedVersion);
        return current.orElseThrow().status() == AnalysisStatus.CONFIRMED
                ? updateConfirmed(patientId, analysisId, expectedVersion, analysisDate, results)
                : updatePending(patientId, analysisId, expectedVersion, analysisDate, results);
    }

    Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                          long expectedVersion,
                                          LocalDate analysisDate,
                                          List<PendingAnalysisResultUpdate> results) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        requireExpectedVersion(expectedVersion);
        if (results == null) throw new IllegalArgumentException("results are required");
        validateAnalysisDateNotFuture(analysisDate);
        validateUpdates(results);

        Optional<BloodAnalysis> current = dao.findById(patientId, analysisId);
        if (current.isEmpty()) return Optional.empty();
        BloodAnalysis pending = current.orElseThrow();
        requireCurrentVersion(pending, expectedVersion);
        if (pending.status() != AnalysisStatus.PENDING_REVIEW) {
            throw new IllegalStateException("Only pending analyses can be updated");
        }

        validateResultIds(pending.results(), results);
        List<NewAnalysisResult> correctedResults = classify(results.stream()
                .map(BloodAnalysisServiceImpl::toResult)
                .toList());
        validateStructuredResults(results, correctedResults);
        List<ExtractionIssue> remainingIssues = remainingIssues(pending, analysisDate, results);

        Optional<BloodAnalysis> updated = dao.updatePending(
                patientId, analysisId, expectedVersion, analysisDate, correctedResults, remainingIssues);
        if (updated.isEmpty()) {
            throw new StaleAnalysisVersionException();
        }
        return updated;
    }

    Optional<BloodAnalysis> updateConfirmed(long patientId, long analysisId,
                                            long expectedVersion,
                                            LocalDate analysisDate,
                                            List<PendingAnalysisResultUpdate> results) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        requireExpectedVersion(expectedVersion);
        validateConfirmedUpdate(analysisDate, results);

        List<NewAnalysisResult> correctedResults = classify(results.stream()
                .map(BloodAnalysisServiceImpl::toResult)
                .toList());
        validateConfirmation(analysisDate, correctedResults);
        validateStructuredResults(results, correctedResults);

        Optional<BloodAnalysis> current = dao.findById(patientId, analysisId);
        if (current.isEmpty()) return Optional.empty();
        BloodAnalysis confirmed = current.orElseThrow();
        requireCurrentVersion(confirmed, expectedVersion);
        if (confirmed.status() != AnalysisStatus.CONFIRMED) {
            throw new IllegalStateException("Only confirmed analyses can be updated");
        }
        validateResultIds(confirmed.results(), results);

        List<ConfirmedAnalysisResultUpdate> replacements = java.util.stream.IntStream
                .range(0, results.size())
                .mapToObj(index -> new ConfirmedAnalysisResultUpdate(
                        results.get(index).id(), correctedResults.get(index)))
                .toList();
        BloodAnalysis updated = dao.updateConfirmed(
                        patientId, analysisId, expectedVersion, analysisDate, replacements)
                .orElseThrow(StaleAnalysisVersionException::new);
        return Optional.of(associateBiomarkers(patientId, updated));
    }

    @Override
    @Transactional
    public Optional<BloodAnalysis> confirm(long patientId, long analysisId,
                                           long expectedVersion,
                                           LocalDate analysisDate,
                                           List<NewAnalysisResult> results) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        requireExpectedVersion(expectedVersion);
        validateConfirmation(analysisDate, results);
        validateResultShapes(results);
        List<NewAnalysisResult> finalResults = classify(results);

        Optional<BloodAnalysis> current = dao.findById(patientId, analysisId);
        if (current.isEmpty()) return Optional.empty();
        if (current.orElseThrow().status() == AnalysisStatus.CONFIRMED) {
            BloodAnalysis confirmed = idempotentConfirmation(current.orElseThrow(), analysisDate, finalResults);
            return Optional.of(associateBiomarkers(patientId, confirmed));
        }
        requireCurrentVersion(current.orElseThrow(), expectedVersion);

        Optional<BloodAnalysis> confirmed = dao.confirmPending(
                patientId, analysisId, expectedVersion, analysisDate, finalResults);
        if (confirmed.isPresent()) {
            return Optional.of(associateBiomarkers(patientId, confirmed.orElseThrow()));
        }

        // Otra solicitud pudo confirmar el análisis entre la lectura y la actualización.
        BloodAnalysis concurrent = dao.findById(patientId, analysisId)
                .orElseThrow(StaleAnalysisVersionException::new);
        if (concurrent.status() == AnalysisStatus.CONFIRMED) {
            BloodAnalysis concurrentlyConfirmed = idempotentConfirmation(concurrent, analysisDate, finalResults);
            return Optional.of(associateBiomarkers(patientId, concurrentlyConfirmed));
        }
        throw new StaleAnalysisVersionException();
    }

    private BloodAnalysis associateBiomarkers(long patientId, BloodAnalysis analysis) {
        List<AnalysisResult> results = analysis.results().stream()
                .map(result -> associateBiomarker(patientId, result))
                .toList();
        return new BloodAnalysis(analysis.id(), analysis.patientId(), analysis.document(), analysis.status(),
                analysis.extractionStatus(), analysis.analysisDate(), results, analysis.extractionIssues(),
                analysis.version(), analysis.createdAt(), analysis.updatedAt(), analysis.confirmedAt());
    }

    private AnalysisResult associateBiomarker(long patientId, AnalysisResult result) {
        var association = biomarkerMatcher.match(result.originalName(), result.unit());
        boolean updated = biomarkerCatalog.updateResultAssociation(patientId, result.id(), association);
        if (!updated) throw new IllegalStateException("Confirmed result is no longer available");
        return new AnalysisResult(result.id(), result.analysisId(), result.position(), result.originalName(),
                result.value(), result.valueType(), result.unit(), result.referenceRange(),
                result.classification(), result.classificationReason(), association);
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

    @Override
    public boolean deleteById(long patientId, long analysisId) {
        requirePositive(patientId, "patientId");
        requirePositive(analysisId, "analysisId");
        return dao.deleteById(patientId, analysisId);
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

    private static void validateUpdates(List<PendingAnalysisResultUpdate> results) {
        Set<Integer> positions = new HashSet<>();
        Set<Long> ids = new HashSet<>();
        boolean valid = results.stream().allMatch(result -> result != null
                && positions.add(result.position())
                && (result.id() == null || ids.add(result.id())));
        if (!valid) throw new IllegalArgumentException("result positions and ids must be unique");
    }

    private static void validateStructuredResults(List<PendingAnalysisResultUpdate> updates,
                                                  List<NewAnalysisResult> results) {
        for (int index = 0; index < results.size(); index++) {
            PendingAnalysisResultUpdate update = updates.get(index);
            NewAnalysisResult result = results.get(index);
            if (update.id() == null && !hasText(result.originalName())) {
                throw validation(index, "originalName", "Ingresá la denominación.");
            }
            if (update.id() == null && !hasText(result.value())) {
                throw validation(index, "value", "Ingresá el valor.");
            }
        }
        validateResultShapes(results);
    }

    private static void validateResultShapes(List<NewAnalysisResult> results) {
        for (int index = 0; index < results.size(); index++) {
            NewAnalysisResult result = results.get(index);
            requireMaximumLength(result.originalName(), ValidationLimits.ANALYSIS_RESULT_NAME_MAX_LENGTH,
                    "result originalName");
            requireMaximumLength(result.value(), ValidationLimits.ANALYSIS_RESULT_VALUE_MAX_LENGTH, "result value");
            requireMaximumLength(result.unit(), ValidationLimits.ANALYSIS_UNIT_MAX_LENGTH, "result unit");
            if (result.referenceRange() != null) {
                requireMaximumLength(result.referenceRange().minimum(), ValidationLimits.ANALYSIS_RANGE_BOUND_MAX_LENGTH,
                        "reference minimum");
                requireMaximumLength(result.referenceRange().maximum(), ValidationLimits.ANALYSIS_RANGE_BOUND_MAX_LENGTH,
                        "reference maximum");
                requireMaximumLength(result.referenceRange().originalText(), ValidationLimits.ANALYSIS_RANGE_TEXT_MAX_LENGTH,
                        "reference originalText");
                validateRangeShape(result, index);
            }
            validateValueShape(result, index);
        }
    }

    private static void validateValueShape(NewAnalysisResult result, int index) {
        if (!hasText(result.value())) return;
        String value = result.value().strip();
        if (result.valueType() == AnalysisValueType.NUMERIC
                && (FragmentClassifier.kindOf(value) != FragmentClassifier.Kind.NUMBER
                || FragmentClassifier.isBound(value) || FragmentClassifier.isTiter(value))) {
            throw validation(index, "value", "Este resultado requiere un valor numérico.");
        }
        if (result.valueType() == AnalysisValueType.NUMERIC_BOUND && !FragmentClassifier.isBound(value)) {
            throw validation(index, "value", "Ingresá un límite, por ejemplo <5 o mayor a 90.");
        }
    }

    private static void validateRangeShape(NewAnalysisResult result, int index) {
        String minimum = result.referenceRange().minimum();
        String maximum = result.referenceRange().maximum();
        if (hasText(minimum) && !isExactNumber(minimum)) {
            throw validation(index, "referenceRange.minimum", "Ingresá un mínimo numérico válido.");
        }
        if (hasText(maximum) && !isExactNumber(maximum)) {
            throw validation(index, "referenceRange.maximum", "Ingresá un máximo numérico válido.");
        }
        String originalText = result.referenceRange().originalText();
        boolean numericResult = result.valueType() == AnalysisValueType.NUMERIC
                || result.valueType() == AnalysisValueType.NUMERIC_BOUND;
        if (numericResult && hasText(originalText)
                && originalText.chars().noneMatch(Character::isDigit)
                && !QUALITATIVE_RANGE.matcher(originalText).find()) {
            throw validation(index, "referenceRange.originalText", "Ingresá un rango válido.");
        }
    }

    private static BloodAnalysisValidationException validation(int index, String field, String message) {
        return validation("results[" + index + "]." + field, message);
    }

    private static BloodAnalysisValidationException validation(String field, String message) {
        return new BloodAnalysisValidationException("Revisá los resultados del análisis.", Map.of(field, message));
    }

    private static boolean isExactNumber(String value) {
        String text = value.strip();
        return FragmentClassifier.kindOf(text) == FragmentClassifier.Kind.NUMBER
                && !FragmentClassifier.isBound(text) && !FragmentClassifier.isTiter(text);
    }

    private static void requireMaximumLength(String value, int maximum, String field) {
        if (value != null && value.strip().length() > maximum) {
            throw new IllegalArgumentException(field + " is too long");
        }
    }

    private static void validateResultIds(List<AnalysisResult> current,
                                          List<PendingAnalysisResultUpdate> updates) {
        Set<Long> currentIds = current.stream().map(AnalysisResult::id).collect(java.util.stream.Collectors.toSet());
        boolean known = updates.stream().allMatch(update -> update.id() == null || currentIds.contains(update.id()));
        if (!known) throw new IllegalArgumentException("result id does not belong to analysis");
    }

    private static NewAnalysisResult toResult(PendingAnalysisResultUpdate update) {
        AnalysisValueType valueType = update.valueType();
        if (valueType == null || valueType == AnalysisValueType.UNKNOWN) {
            valueType = inferValueType(update.value());
        }
        return new NewAnalysisResult(update.position(), update.originalName(), update.value(), valueType,
                update.unit(), update.referenceRange(), update.classification(), update.classificationReason());
    }

    private static AnalysisValueType inferValueType(String value) {
        if (!hasText(value)) return AnalysisValueType.UNKNOWN;
        String trimmed = value.strip();
        if (FragmentClassifier.isBound(trimmed)) return AnalysisValueType.NUMERIC_BOUND;
        if (FragmentClassifier.isTiter(trimmed)) return AnalysisValueType.QUALITATIVE;
        return switch (FragmentClassifier.kindOf(trimmed)) {
            case NUMBER -> AnalysisValueType.NUMERIC;
            case TEXT -> AnalysisValueType.QUALITATIVE;
            default -> AnalysisValueType.UNKNOWN;
        };
    }

    private static List<ExtractionIssue> remainingIssues(BloodAnalysis current, LocalDate analysisDate,
                                                          List<PendingAnalysisResultUpdate> updates) {
        Map<Integer, AnalysisResult> currentByPosition = new HashMap<>();
        current.results().forEach(result -> currentByPosition.put(result.position(), result));
        Map<Long, PendingAnalysisResultUpdate> updatesById = new HashMap<>();
        updates.stream().filter(update -> update.id() != null)
                .forEach(update -> updatesById.put(update.id(), update));

        return current.extractionIssues().stream()
                .map(issue -> remapIssue(issue, analysisDate, currentByPosition, updatesById))
                .filter(Objects::nonNull)
                .toList();
    }

    private static ExtractionIssue remapIssue(ExtractionIssue issue, LocalDate analysisDate,
                                               Map<Integer, AnalysisResult> currentByPosition,
                                               Map<Long, PendingAnalysisResultUpdate> updatesById) {
        if (!issue.code().concernsResult()) {
            return analysisDate == null ? issue : null;
        }
        AnalysisResult currentResult = currentByPosition.get(issue.resultPosition());
        if (currentResult == null) return null;
        PendingAnalysisResultUpdate update = updatesById.get(currentResult.id());
        if (update == null || issueResolved(issue.code(), update)) return null;
        return ExtractionIssue.forResult(update.position(), issue.code());
    }

    private static boolean issueResolved(ExtractionIssueCode code, PendingAnalysisResultUpdate update) {
        return switch (code) {
            case UNIT_NOT_EXTRACTED -> hasText(update.unit());
            case RANGE_NOT_EXTRACTED -> hasRange(update);
            case DATE_NOT_EXTRACTED, DATE_REVIEW_REQUIRED -> false;
        };
    }

    private static boolean hasRange(PendingAnalysisResultUpdate update) {
        if (update.referenceRange() == null) return false;
        return hasText(update.referenceRange().minimum())
                || hasText(update.referenceRange().maximum())
                || hasText(update.referenceRange().originalText());
    }

    private void validateConfirmation(LocalDate analysisDate, List<NewAnalysisResult> results) {
        if (analysisDate == null) throw validation("analysisDate", "Ingresá la fecha del análisis.");
        validateAnalysisDateNotFuture(analysisDate);
        if (results == null || results.isEmpty()) {
            throw validation("results", "Agregá al menos un resultado.");
        }
        validateResultPositions(results);
        for (int index = 0; index < results.size(); index++) {
            if (!hasText(results.get(index).originalName())) {
                throw validation(index, "originalName", "Ingresá la denominación.");
            }
            if (!hasText(results.get(index).value())) {
                throw validation(index, "value", "Ingresá el valor.");
            }
        }
    }

    private void validateConfirmedUpdate(LocalDate analysisDate,
                                         List<PendingAnalysisResultUpdate> results) {
        if (analysisDate == null) throw validation("analysisDate", "Ingresá la fecha del análisis.");
        validateAnalysisDateNotFuture(analysisDate);
        if (results == null || results.isEmpty()) {
            throw validation("results", "Agregá al menos un resultado.");
        }
        validateUpdates(results);
    }

    private void validateAnalysisDateNotFuture(LocalDate analysisDate) {
        if (analysisDate != null && analysisDate.isAfter(LocalDate.now(clock))) {
            throw validation("analysisDate", "La fecha del análisis no puede ser posterior a hoy.");
        }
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
                    || actual.classification() != expected.classification()
                    || actual.classificationReason() != expected.classificationReason()) {
                return false;
            }
        }
        return true;
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    private static void requireCurrentVersion(BloodAnalysis analysis, long expectedVersion) {
        if (analysis.version() != expectedVersion) throw new StaleAnalysisVersionException();
    }

    private static void requireExpectedVersion(long expectedVersion) {
        if (expectedVersion < 0) throw new IllegalArgumentException("expectedVersion must not be negative");
    }

    private static void requirePositive(long id, String field) {
        if (id <= 0) throw new IllegalArgumentException(field + " must be positive");
    }
}
