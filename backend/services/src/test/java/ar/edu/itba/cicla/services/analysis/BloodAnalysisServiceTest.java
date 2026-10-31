package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.interfaces.analysis.PdfDocumentProcessor;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.ConfirmedAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.BloodAnalysisValidationException;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.analysis.exception.StaleAnalysisVersionException;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

class BloodAnalysisServiceTest {
    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-10-29T12:00:00Z"), ZoneOffset.UTC);
    private static final LabReportExtractor NO_EXTRACTION = pdf -> ExtractedAnalysis.failed();

    @Test
    void uploadStoresWhatTheExtractorRecognized() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        UUID key = UUID.randomUUID();
        NewAnalysisDocument document = new NewAnalysisDocument("analysis.pdf", "application/pdf", TestPdfs.onePage());
        List<NewAnalysisResult> extracted = List.of(result(0, "GLUCEMIA"), result(1, "UREMIA"));
        List<ExtractionIssue> issues = List.of(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_NOT_EXTRACTED),
                ExtractionIssue.forResult(1, ExtractionIssueCode.UNIT_NOT_EXTRACTED));
        LabReportExtractor extractor = pdf -> new ExtractedAnalysis(null, ExtractionStatus.PARTIAL, extracted, issues);
        BloodAnalysis created = persistedAnalysis(requestWith(key, TestPdfs.onePage()));
        when(dao.createPending(eq(7L), any())).thenReturn(created);

        assertSame(created, service(dao, extractor).upload(7L, key, document));

        verify(dao).createPending(eq(7L), argThat(request -> request.extractionStatus() == ExtractionStatus.PARTIAL
                && request.results().equals(extracted) && request.extractionIssues().equals(issues)
                && request.analysisDate() == null));
    }

    @Test
    void processingFailureBeforeValidationNeverReachesPersistence() {
        for (RuntimeException failure : List.of(new IllegalStateException("Synthetic processor failure"),
                new IllegalArgumentException("Synthetic processor failure"))) {
            BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
            BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
            PdfDocumentProcessor unavailable = (document, extract) -> { throw failure; };
            var service = new BloodAnalysisServiceImpl(dao, unavailable, new BiomarkerMatcher(catalog), catalog, CLOCK);
            var corrupt = new NewAnalysisDocument("synthetic.pdf", "application/pdf",
                    "%PDF-1.7 synthetic invalid document".getBytes(java.nio.charset.StandardCharsets.US_ASCII));

            assertSame(failure, assertThrows(RuntimeException.class,
                    () -> service.upload(7L, UUID.randomUUID(), corrupt)));

            verify(dao, never()).createPending(anyLong(), any());
            verifyNoInteractions(catalog);
        }
    }

    @Test
    void extractionWithRepeatedPositionsIsTreatedAsFailed() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LabReportExtractor inconsistent = pdf -> new ExtractedAnalysis(null, ExtractionStatus.PARTIAL,
                List.of(result(0, "GLUCEMIA"), result(0, "UREMIA")), List.of());
        NewAnalysisDocument document = new NewAnalysisDocument("analysis.pdf", "application/pdf", TestPdfs.onePage());
        when(dao.createPending(eq(7L), any())).thenReturn(persistedAnalysis(validRequest()));

        service(dao, inconsistent).upload(7L, UUID.randomUUID(), document);

        verify(dao).createPending(eq(7L), argThat(request -> request.extractionStatus() == ExtractionStatus.FAILED
                && request.results().isEmpty()));
    }

    @Test
    void retryingAnUploadDoesNotExtractAgain() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LabReportExtractor extractor = mock(LabReportExtractor.class);
        NewBloodAnalysis request = validRequest();
        BloodAnalysis original = persistedAnalysis(request);
        when(dao.findByIdempotencyKey(7L, request.idempotencyKey())).thenReturn(Optional.of(original));

        BloodAnalysis result = service(dao, extractor)
                .upload(7L, request.idempotencyKey(), request.document());

        assertSame(original, result);
        verifyNoInteractions(extractor);
        verify(dao, never()).createPending(anyLong(), any());
    }

    @Test
    void invalidDocumentsAreNotExtracted() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LabReportExtractor extractor = mock(LabReportExtractor.class);
        NewAnalysisDocument corrupt = new NewAnalysisDocument("analysis.pdf", "application/pdf",
                "%PDF-1.7 dañado".getBytes(java.nio.charset.StandardCharsets.UTF_8));

        assertThrows(InvalidAnalysisDocumentException.class,
                () -> service(dao, extractor).upload(7L, UUID.randomUUID(), corrupt));

        verifyNoInteractions(extractor);
        verify(dao, never()).createPending(anyLong(), any());
    }

    @Test
    void createsPendingAnalysisAssociatedWithAuthenticatedPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewBloodAnalysis request = validRequest();
        BloodAnalysis created = persistedAnalysis(request);
        when(dao.createPending(7L, request)).thenReturn(created);

        BloodAnalysis result = service(dao, NO_EXTRACTION).createPending(7L, request);

        assertSame(created, result);
        verify(dao).createPending(7L, request);
    }

    @Test
    void recalculatesClassificationInsteadOfTrustingTheClient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewAnalysisResult clientResult = new NewAnalysisResult(0, "Glucosa", "92",
                AnalysisValueType.NUMERIC, "mg/dL", new ReferenceRange("70", "100", "70-100"),
                ResultClassification.ABOVE_RANGE);
        NewBloodAnalysis request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("analysis.pdf", "application/pdf", TestPdfs.onePage()),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED, List.of(clientResult));
        when(dao.createPending(eq(7L), any())).thenReturn(persistedAnalysis(request));

        service(dao, NO_EXTRACTION).createPending(7L, request);

        verify(dao).createPending(eq(7L), argThat(classified -> {
            NewAnalysisResult result = classified.results().getFirst();
            return result.classification() == ResultClassification.WITHIN_RANGE
                    && result.classificationReason() == ClassificationReason.VALUE_WITHIN_RANGE;
        }));
    }

    @Test
    void readsAnalysisAndDocumentScopedToPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis analysis = persistedAnalysis(validRequest());
        AnalysisDocument document = new AnalysisDocument(analysis.document(), new byte[]{1, 2, 3});
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(analysis));
        when(dao.findDocumentByAnalysisId(7L, 11L)).thenReturn(Optional.of(document));
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        assertEquals(Optional.of(analysis), service.findById(7L, 11L));
        assertEquals(Optional.of(document), service.findDocumentByAnalysisId(7L, 11L));

        verify(dao).findById(7L, 11L);
        verify(dao).findDocumentByAnalysisId(7L, 11L);
    }

    @Test
    void deletesAnalysisScopedToPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        when(dao.deleteById(7L, 11L)).thenReturn(true);

        boolean deleted = service(dao, NO_EXTRACTION).deleteById(7L, 11L);

        assertEquals(true, deleted);
        verify(dao).deleteById(7L, 11L);
    }

    @Test
    void reportsWhenAnalysisCannotBeDeleted() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        when(dao.deleteById(7L, 99L)).thenReturn(false);

        boolean deleted = service(dao, NO_EXTRACTION).deleteById(7L, 99L);

        assertEquals(false, deleted);
        verify(dao).deleteById(7L, 99L);
    }

    @Test
    void invalidIdentifiersDoNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        assertThrows(IllegalArgumentException.class, () -> service.createPending(0, validRequest()));
        assertThrows(IllegalArgumentException.class, () -> service.listPending(0));
        assertThrows(IllegalArgumentException.class, () -> service.listConfirmed(0));
        assertThrows(IllegalArgumentException.class, () -> service.findById(7L, 0));
        assertThrows(IllegalArgumentException.class, () -> service.findDocumentByAnalysisId(-1, 11L));
        assertThrows(IllegalArgumentException.class, () -> service.deleteById(0, 11L));
        assertThrows(IllegalArgumentException.class, () -> service.deleteById(7L, -1));

        verifyNoInteractions(dao);
    }

    @Test
    void listsConfirmedAnalysesInPersistenceOrderUsingPatientScope() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis newest = confirmedAnalysis(12L, LocalDate.of(2026, 10, 11));
        BloodAnalysis oldest = confirmedAnalysis(11L, LocalDate.of(2026, 9, 1));
        when(dao.findConfirmedByPatientId(7L)).thenReturn(List.of(newest, oldest));

        List<BloodAnalysis> result = service(dao, NO_EXTRACTION).listConfirmed(7L);

        assertEquals(List.of(newest, oldest), result);
        assertThrows(UnsupportedOperationException.class, () -> result.add(newest));
        verify(dao).findConfirmedByPatientId(7L);
    }

    @Test
    void listsPendingAnalysesInPersistenceOrderUsingPatientScope() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        when(dao.findPendingByPatientId(7L)).thenReturn(List.of(pending));

        List<BloodAnalysis> result = service(dao, NO_EXTRACTION).listPending(7L);

        assertEquals(List.of(pending), result);
        assertThrows(UnsupportedOperationException.class, () -> result.add(pending));
        verify(dao).findPendingByPatientId(7L);
    }

    @Test
    void invalidDocumentDoesNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);
        NewBloodAnalysis request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("analysis.txt", "text/plain", new byte[]{1}),
                LocalDate.of(2026, 10, 10), ExtractionStatus.FAILED, List.of());

        var exception = assertThrows(InvalidAnalysisDocumentException.class,
                () -> service.createPending(7L, request));
        assertEquals(DocumentRejectionReason.UNSUPPORTED_DOCUMENT_TYPE, exception.reason());

        verifyNoInteractions(dao);
    }

    @Test
    void duplicatedResultPositionsDoNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);
        NewAnalysisResult first = result(0, "Glucosa");
        NewAnalysisResult second = result(0, "Hemoglobina");
        NewBloodAnalysis request = new NewBloodAnalysis(UUID.randomUUID(),
                new NewAnalysisDocument("analysis.pdf", "application/pdf", TestPdfs.onePage()),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED, List.of(first, second));

        assertThrows(IllegalArgumentException.class, () -> service.createPending(7L, request));

        verifyNoInteractions(dao);
    }

    @Test
    void retryWithSameKeyAndDocumentReturnsOriginalAnalysis() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewBloodAnalysis request = validRequest();
        BloodAnalysis original = persistedAnalysis(request);
        when(dao.findByIdempotencyKey(7L, request.idempotencyKey())).thenReturn(Optional.of(original));

        BloodAnalysis result = service(dao, NO_EXTRACTION).createPending(7L, request);

        assertSame(original, result);
        verify(dao, never()).createPending(anyLong(), any());
    }

    @Test
    void reusingKeyWithAnotherDocumentIsRejected() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewBloodAnalysis request = validRequest();
        NewBloodAnalysis other = requestWith(request.idempotencyKey(), TestPdfs.withOwnerPasswordOnly());
        when(dao.findByIdempotencyKey(7L, request.idempotencyKey()))
                .thenReturn(Optional.of(persistedAnalysis(other)));

        assertThrows(IdempotencyKeyReusedException.class,
                () -> service(dao, NO_EXTRACTION).createPending(7L, request));

        verify(dao, never()).createPending(anyLong(), any());
    }

    @Test
    void concurrentRetryReturnsAnalysisCreatedByTheOtherRequest() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewBloodAnalysis request = validRequest();
        BloodAnalysis concurrent = persistedAnalysis(request);
        when(dao.findByIdempotencyKey(7L, request.idempotencyKey()))
                .thenReturn(Optional.empty(), Optional.of(concurrent));
        when(dao.createPending(7L, request)).thenThrow(new DuplicateIdempotencyKeyException());

        BloodAnalysis result = service(dao, NO_EXTRACTION).createPending(7L, request);

        assertSame(concurrent, result);
    }

    @Test
    void uploadCreatesPendingAnalysisWithoutResultsUntilExtractionExists() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        UUID key = UUID.randomUUID();
        NewAnalysisDocument document = new NewAnalysisDocument("analysis.pdf", "application/pdf", TestPdfs.onePage());
        BloodAnalysis created = persistedAnalysis(requestWith(key, TestPdfs.onePage()));
        when(dao.createPending(eq(7L), any())).thenReturn(created);

        assertSame(created, service(dao, NO_EXTRACTION).upload(7L, key, document));

        verify(dao).createPending(eq(7L), argThat(request -> request.idempotencyKey().equals(key)
                && request.extractionStatus() == ExtractionStatus.FAILED
                && request.results().isEmpty() && request.analysisDate() == null));
    }

    @Test
    void fileNamesLongerThanTheColumnDoNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewAnalysisDocument document = new NewAnalysisDocument("a".repeat(252) + ".pdf", "application/pdf",
                TestPdfs.onePage());

        assertThrows(IllegalArgumentException.class,
                () -> service(dao, NO_EXTRACTION).upload(7L, UUID.randomUUID(), document));

        verifyNoInteractions(dao);
    }

    @Test
    void updatesPendingDraftAssociatedWithPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis current = persistedAnalysis(validRequest());
        LocalDate correctedDate = LocalDate.of(2026, 10, 11);
        List<NewAnalysisResult> correctedResults = List.of(result(0, "Glucosa"));
        List<PendingAnalysisResultUpdate> corrections = List.of(update(null, 0, "Glucosa", "92",
                AnalysisValueType.NUMERIC, "mg/dL", null));
        BloodAnalysis updated = new BloodAnalysis(
                current.id(), current.patientId(), current.document(), current.status(),
                current.extractionStatus(), correctedDate, current.results(), current.extractionIssues(),
                current.createdAt(), current.updatedAt(), current.confirmedAt());
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        when(dao.updatePending(7L, 11L, 0L, correctedDate, correctedResults, List.of()))
                .thenReturn(Optional.of(updated));

        Optional<BloodAnalysis> result = service(dao, NO_EXTRACTION)
                .update(7L, 11L, 0L, correctedDate, corrections);

        assertEquals(Optional.of(updated), result);
        verify(dao, times(2)).findById(7L, 11L);
        verify(dao).updatePending(7L, 11L, 0L, correctedDate, correctedResults, List.of());
        verify(dao, never()).updateConfirmed(anyLong(), anyLong(), anyLong(), any(), any());
    }

    @Test
    void missingAnalysisDoesNotReachUpdate() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        when(dao.findById(7L, 99L)).thenReturn(Optional.empty());

        Optional<BloodAnalysis> result = service(dao, NO_EXTRACTION)
                .update(7L, 99L, 0L, null, List.of());

        assertEquals(Optional.empty(), result);
        verify(dao).findById(7L, 99L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void rejectsAnUpdateLoadedWithAStaleVersion() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis current = persistedAnalysis(validRequest());
        BloodAnalysis newer = new BloodAnalysis(
                current.id(), current.patientId(), current.document(), current.status(),
                current.extractionStatus(), current.analysisDate(), current.results(), current.extractionIssues(),
                1L, current.createdAt(), current.updatedAt(), current.confirmedAt());
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(newer));

        assertThrows(StaleAnalysisVersionException.class, () -> service(dao, NO_EXTRACTION)
                .update(7L, 11L, 0L, null, List.of()));

        verify(dao).findById(7L, 11L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void rejectsAnUpdateThatLosesTheAtomicVersionRace() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis current = persistedAnalysis(validRequest());
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        when(dao.updatePending(7L, 11L, 0L, null, List.of(), List.of()))
                .thenReturn(Optional.empty());

        assertThrows(StaleAnalysisVersionException.class, () -> service(dao, NO_EXTRACTION)
                .update(7L, 11L, 0L, null, List.of()));

        verify(dao, times(2)).findById(7L, 11L);
        verify(dao).updatePending(7L, 11L, 0L, null, List.of(), List.of());
    }

    @Test
    void confirmedAnalysisDoesNotReachUpdate() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        BloodAnalysis confirmed = new BloodAnalysis(
                pending.id(), pending.patientId(), pending.document(), AnalysisStatus.CONFIRMED,
                pending.extractionStatus(), pending.analysisDate(), pending.results(), pending.extractionIssues(),
                pending.createdAt(), pending.updatedAt(), Instant.parse("2026-10-12T13:00:00Z"));
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(confirmed));
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        assertThrows(IllegalStateException.class,
                () -> service.updatePending(7L, 11L, 0L, confirmed.analysisDate(), List.of()));

        verify(dao).findById(7L, 11L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void invalidDraftDoesNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);
        List<PendingAnalysisResultUpdate> duplicates = List.of(
                update(null, 0, "Glucosa", "92", null, "mg/dL", null),
                update(null, 0, "Hemoglobina", "13", null, "g/dL", null));

        assertThrows(IllegalArgumentException.class,
                () -> service.updatePending(7L, 11L, 0L, null, null));
        assertThrows(IllegalArgumentException.class,
                () -> service.updatePending(7L, 11L, 0L, null, duplicates));
        assertThrows(IllegalArgumentException.class,
                () -> service.updatePending(0, 11L, 0L, null, List.of()));

        verifyNoInteractions(dao);
    }

    @Test
    void keepsOnlyUnresolvedIssuesAndFollowsRowsWhenTheyMove() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis base = persistedAnalysis(validRequest());
        List<AnalysisResult> currentResults = List.of(
                new AnalysisResult(31L, 11L, 0, "Glucosa", "92", AnalysisValueType.NUMERIC,
                        null, null, ResultClassification.UNCLASSIFIED),
                new AnalysisResult(32L, 11L, 1, "Uremia", "29", AnalysisValueType.NUMERIC,
                        null, null, ResultClassification.UNCLASSIFIED));
        List<ExtractionIssue> currentIssues = List.of(
                ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_REVIEW_REQUIRED),
                ExtractionIssue.forResult(0, ExtractionIssueCode.UNIT_NOT_EXTRACTED),
                ExtractionIssue.forResult(0, ExtractionIssueCode.RANGE_NOT_EXTRACTED),
                ExtractionIssue.forResult(1, ExtractionIssueCode.UNIT_NOT_EXTRACTED));
        BloodAnalysis current = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                ExtractionStatus.PARTIAL, base.analysisDate(), currentResults, currentIssues,
                base.createdAt(), base.updatedAt(), base.confirmedAt());
        LocalDate reviewedDate = LocalDate.of(2026, 10, 11);
        ReferenceRange glucoseRange = new ReferenceRange("70", "100", "70-100");
        List<PendingAnalysisResultUpdate> corrections = List.of(
                update(32L, 0, "Uremia", "29", null, null, null),
                update(31L, 1, "Glucosa", "92", null, "mg/dL", glucoseRange),
                update(null, 2, "Anticuerpos", "<5", null, null, null));
        List<NewAnalysisResult> saved = List.of(
                new NewAnalysisResult(0, "Uremia", "29", AnalysisValueType.NUMERIC, null, null,
                        ResultClassification.UNCLASSIFIED, ClassificationReason.MISSING_REFERENCE_RANGE),
                new NewAnalysisResult(1, "Glucosa", "92", AnalysisValueType.NUMERIC, "mg/dL", glucoseRange,
                        ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE),
                new NewAnalysisResult(2, "Anticuerpos", "<5", AnalysisValueType.NUMERIC_BOUND, null, null,
                        ResultClassification.UNCLASSIFIED, ClassificationReason.BOUNDED_VALUE));
        List<ExtractionIssue> remaining = List.of(
                ExtractionIssue.forResult(0, ExtractionIssueCode.UNIT_NOT_EXTRACTED));
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        when(dao.updatePending(7L, 11L, 0L, reviewedDate, saved, remaining)).thenReturn(Optional.of(current));

        service(dao, NO_EXTRACTION)
                .updatePending(7L, 11L, 0L, reviewedDate, corrections);

        verify(dao).updatePending(7L, 11L, 0L, reviewedDate, saved, remaining);
    }

    @Test
    void deletingAResultAlsoDeletesItsIssues() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis base = persistedAnalysis(validRequest());
        BloodAnalysis current = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                ExtractionStatus.PARTIAL, base.analysisDate(), List.of(
                new AnalysisResult(31L, 11L, 0, "Glucosa", "92", AnalysisValueType.NUMERIC,
                        null, null, ResultClassification.UNCLASSIFIED)), List.of(
                ExtractionIssue.forResult(0, ExtractionIssueCode.UNIT_NOT_EXTRACTED)),
                base.createdAt(), base.updatedAt(), base.confirmedAt());
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        when(dao.updatePending(7L, 11L, 0L, current.analysisDate(), List.of(), List.of()))
                .thenReturn(Optional.of(current));

        service(dao, NO_EXTRACTION)
                .updatePending(7L, 11L, 0L, current.analysisDate(), List.of());

        verify(dao).updatePending(7L, 11L, 0L, current.analysisDate(), List.of(), List.of());
    }

    @Test
    void rejectsAResultIdThatDoesNotBelongToTheAnalysis() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis base = persistedAnalysis(validRequest());
        BloodAnalysis current = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                base.extractionStatus(), base.analysisDate(), List.of(
                new AnalysisResult(31L, 11L, 0, "Glucosa", "92", AnalysisValueType.NUMERIC,
                        "mg/dL", null, ResultClassification.UNCLASSIFIED)), List.of(),
                base.createdAt(), base.updatedAt(), base.confirmedAt());
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        assertThrows(IllegalArgumentException.class, () -> service.updatePending(7L, 11L, 0L,
                current.analysisDate(), List.of(update(999L, 0, "Glucosa", "92",
                        AnalysisValueType.NUMERIC, "mg/dL", null))));

        verify(dao).findById(7L, 11L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void rejectsInvalidNumericValuesAndIncompleteNewResults() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis base = persistedAnalysis(validRequest());
        BloodAnalysis current = new BloodAnalysis(base.id(), base.patientId(), base.document(), base.status(),
                base.extractionStatus(), base.analysisDate(), List.of(
                new AnalysisResult(31L, 11L, 0, "Glucosa", "92", AnalysisValueType.NUMERIC,
                        "mg/dL", null, ResultClassification.UNCLASSIFIED)), List.of(),
                base.createdAt(), base.updatedAt(), base.confirmedAt());
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        BloodAnalysisValidationException valueError = assertThrows(BloodAnalysisValidationException.class,
                () -> service.updatePending(7L, 11L, 0L,
                current.analysisDate(), List.of(update(31L, 0, "Glucosa", "hola",
                        AnalysisValueType.NUMERIC, "mg/dL", null))));
        assertEquals("Este resultado requiere un valor numérico.",
                valueError.fieldErrors().get("results[0].value"));
        BloodAnalysisValidationException nameError = assertThrows(BloodAnalysisValidationException.class,
                () -> service.updatePending(7L, 11L, 0L,
                current.analysisDate(), List.of(update(null, 0, "", "",
                        null, null, null))));
        assertEquals("Ingresá la denominación.", nameError.fieldErrors().get("results[0].originalName"));
        BloodAnalysisValidationException rangeError = assertThrows(BloodAnalysisValidationException.class,
                () -> service.updatePending(7L, 11L, 0L,
                current.analysisDate(), List.of(update(31L, 0, "Glucosa", "92",
                        AnalysisValueType.NUMERIC, "mg/dL", new ReferenceRange(null, null, "hola")))));
        assertEquals("Ingresá un rango válido.",
                rangeError.fieldErrors().get("results[0].referenceRange.originalText"));

        verify(dao, times(3)).findById(7L, 11L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void confirmationUsesBackendClinicalValidation() {
        BloodAnalysisServiceImpl service = service(mock(BloodAnalysisDao.class), NO_EXTRACTION);
        NewAnalysisResult invalid = new NewAnalysisResult(0, "Glucosa", "hola", AnalysisValueType.NUMERIC,
                "mg/dL", new ReferenceRange(null, null, "70 - 100"), ResultClassification.UNCLASSIFIED);

        BloodAnalysisValidationException error = assertThrows(BloodAnalysisValidationException.class,
                () -> service.confirm(7L, 11L, 0L, LocalDate.of(2026, 10, 12), List.of(invalid)));

        assertEquals("Este resultado requiere un valor numérico.",
                error.fieldErrors().get("results[0].value"));
    }

    @Test
    void rejectsFutureDraftDateBeforeLoadingTheAnalysis() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        assertThrows(IllegalArgumentException.class, () -> service.updatePending(7L, 11L, 0L,
                LocalDate.of(2026, 10, 30), List.of()));

        verifyNoInteractions(dao);
    }

    @Test
    void rejectsFutureConfirmationDateBeforeLoadingTheAnalysis() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);

        BloodAnalysisValidationException error = assertThrows(BloodAnalysisValidationException.class,
                () -> service.confirm(7L, 11L, 0L, LocalDate.of(2026, 10, 30),
                        List.of(result(0, "Glucosa"))));

        assertEquals("La fecha del análisis no puede ser posterior a hoy.",
                error.fieldErrors().get("analysisDate"));
        verifyNoInteractions(dao);
    }

    @Test
    void updatesConfirmedAnalysisRecalculatingClassificationAndAssociations() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        BloodAnalysis current = confirmedAnalysis(pending, LocalDate.of(2026, 10, 10),
                List.of(result(0, "Glucemia")));
        ReferenceRange glucoseRange = new ReferenceRange("70", "100", "70 - 100 mg/dl");
        ReferenceRange tshRange = new ReferenceRange("0,4", "4,0", "0,4 - 4,0 mUI/L");
        List<PendingAnalysisResultUpdate> corrections = List.of(
                update(31L, 0, "Glucemia (1):", "105", AnalysisValueType.UNKNOWN, "mg/dl",
                        new ReferenceRange(null, null, "70 - 100 mg/dl")),
                update(null, 1, "TSH", "2,1", null, "mUI/L",
                        new ReferenceRange("99", "100", "0,4 - 4,0 mUI/L")));
        List<NewAnalysisResult> recalculated = List.of(
                new NewAnalysisResult(0, "Glucemia (1):", "105", AnalysisValueType.NUMERIC, "mg/dl",
                        glucoseRange, ResultClassification.ABOVE_RANGE,
                        ClassificationReason.VALUE_ABOVE_MAXIMUM),
                new NewAnalysisResult(1, "TSH", "2,1", AnalysisValueType.NUMERIC, "mUI/L", tshRange,
                        ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE));
        List<ConfirmedAnalysisResultUpdate> replacements = List.of(
                new ConfirmedAnalysisResultUpdate(31L, recalculated.getFirst()),
                new ConfirmedAnalysisResultUpdate(null, recalculated.get(1)));
        BloodAnalysis persisted = confirmedAnalysis(pending, LocalDate.of(2026, 10, 12), recalculated);
        BiomarkerDefinition glucose = new BiomarkerDefinition(
                "GLUCOSE_SERUM_PLASMA", "Glucosa", "http://loinc.org", "2345-7", "2.83",
                "Glucose [Mass/volume] in Serum or Plasma", "MCnc", "Ser/Plas", "Qn", null, true,
                List.of("Glucemia"), List.of(new BiomarkerUnit("mg/dl", "mg/dL", "mg/dL")));
        BiomarkerAssociation glucoseAssociation = BiomarkerAssociation.matched(
                AssociationReason.NORMALIZED_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA");
        BiomarkerAssociation tshAssociation = BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));
        when(dao.updateConfirmed(7L, 11L, 0L, LocalDate.of(2026, 10, 12), replacements))
                .thenReturn(Optional.of(persisted));
        when(catalog.findActiveByNormalizedAlias("GLUCEMIA")).thenReturn(List.of(glucose));
        when(catalog.updateResultAssociation(7L, 31L, glucoseAssociation)).thenReturn(true);
        when(catalog.updateResultAssociation(7L, 32L, tshAssociation)).thenReturn(true);

        BloodAnalysis updated = service(dao, NO_EXTRACTION, catalog)
                .update(7L, 11L, 0L, LocalDate.of(2026, 10, 12), corrections)
                .orElseThrow();

        assertEquals(ResultClassification.ABOVE_RANGE, updated.results().getFirst().classification());
        assertEquals(ClassificationReason.VALUE_ABOVE_MAXIMUM,
                updated.results().getFirst().classificationReason());
        assertEquals(glucoseAssociation, updated.results().getFirst().association());
        assertEquals(tshAssociation, updated.results().get(1).association());
        verify(dao).updateConfirmed(7L, 11L, 0L, LocalDate.of(2026, 10, 12), replacements);
        verify(dao, never()).updatePending(anyLong(), anyLong(), anyLong(), any(), any(), any());
        verify(dao, times(2)).findById(7L, 11L);
        verify(catalog).updateResultAssociation(7L, 31L, glucoseAssociation);
        verify(catalog).updateResultAssociation(7L, 32L, tshAssociation);
    }

    @Test
    void confirmedUpdateReturnsEmptyForAMissingAnalysis() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        when(dao.findById(7L, 99L)).thenReturn(Optional.empty());

        Optional<BloodAnalysis> updated = service(dao, NO_EXTRACTION)
                .updateConfirmed(7L, 99L, 0L, LocalDate.of(2026, 10, 12),
                        List.of(update(null, 0, "Glucosa", "92", null, "mg/dL", null)));

        assertEquals(Optional.empty(), updated);
        verify(dao).findById(7L, 99L);
        verify(dao, never()).updateConfirmed(anyLong(), anyLong(), anyLong(), any(), any());
    }

    @Test
    void pendingAnalysisDoesNotReachConfirmedUpdatePersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(persistedAnalysis(validRequest())));

        assertThrows(IllegalStateException.class, () -> service(dao, NO_EXTRACTION)
                .updateConfirmed(7L, 11L, 0L, LocalDate.of(2026, 10, 12),
                        List.of(update(null, 0, "Glucosa", "92", null, "mg/dL", null))));

        verify(dao, never()).updateConfirmed(anyLong(), anyLong(), anyLong(), any(), any());
    }

    @Test
    void invalidConfirmedUpdateDoesNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<PendingAnalysisResultUpdate> duplicatePositions = List.of(
                update(null, 0, "Glucosa", "92", null, "mg/dL", null),
                update(null, 0, "TSH", "2,1", null, "mUI/L", null));
        List<PendingAnalysisResultUpdate> blankName = List.of(
                update(null, 0, " ", "92", null, "mg/dL", null));

        assertThrows(IllegalArgumentException.class,
                () -> service.updateConfirmed(7L, 11L, 0L, null, List.of()));
        assertThrows(IllegalArgumentException.class,
                () -> service.updateConfirmed(7L, 11L, 0L, LocalDate.of(2026, 10, 30), List.of()));
        assertThrows(IllegalArgumentException.class,
                () -> service.updateConfirmed(7L, 11L, 0L, date, List.of()));
        assertThrows(IllegalArgumentException.class,
                () -> service.updateConfirmed(7L, 11L, 0L, date, duplicatePositions));
        assertThrows(IllegalArgumentException.class,
                () -> service.updateConfirmed(7L, 11L, 0L, date, blankName));

        verifyNoInteractions(dao);
    }

    @Test
    void rejectsAConfirmedResultIdThatDoesNotBelongToTheAnalysis() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        BloodAnalysis current = confirmedAnalysis(pending, LocalDate.of(2026, 10, 10),
                List.of(result(0, "Glucosa")));
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(current));

        assertThrows(IllegalArgumentException.class, () -> service(dao, NO_EXTRACTION)
                .updateConfirmed(7L, 11L, 0L, LocalDate.of(2026, 10, 12),
                        List.of(update(999L, 0, "Glucosa", "92", null, "mg/dL", null))));

        verify(dao, never()).updateConfirmed(anyLong(), anyLong(), anyLong(), any(), any());
    }

    @Test
    void confirmsPendingAnalysisDatedTodayAssociatedWithPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        LocalDate date = LocalDate.of(2026, 10, 29);
        List<NewAnalysisResult> results = List.of(result(0, "Glucosa"));
        BloodAnalysis confirmed = confirmedAnalysis(pending, date, results);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(pending));
        when(dao.confirmPending(7L, 11L, 0L, date, results)).thenReturn(Optional.of(confirmed));

        Optional<BloodAnalysis> response = service(dao, NO_EXTRACTION)
                .confirm(7L, 11L, 0L, date, results);

        assertEquals(Optional.of(confirmed), response);
        verify(dao).findById(7L, 11L);
        verify(dao).confirmPending(7L, 11L, 0L, date, results);
    }

    @Test
    void confirmationReclassifiesEqualityAgainstAStrictUpperBound() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        LocalDate date = LocalDate.of(2026, 10, 12);
        NewAnalysisResult requested = new NewAnalysisResult(0, "Resultado", "10", AnalysisValueType.NUMERIC,
                "mg/dL", new ReferenceRange(null, null, "< 10"), ResultClassification.UNCLASSIFIED);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(pending));
        when(dao.confirmPending(eq(7L), eq(11L), eq(0L), eq(date), any())).thenAnswer(invocation -> {
            @SuppressWarnings("unchecked")
            List<NewAnalysisResult> classified = invocation.getArgument(4, List.class);
            return Optional.of(confirmedAnalysis(pending, date, classified));
        });

        service(dao, NO_EXTRACTION).confirm(7L, 11L, 0L, date, List.of(requested));

        @SuppressWarnings("unchecked")
        org.mockito.ArgumentCaptor<List<NewAnalysisResult>> results = org.mockito.ArgumentCaptor.forClass(List.class);
        verify(dao).confirmPending(eq(7L), eq(11L), eq(0L), eq(date), results.capture());
        NewAnalysisResult classified = results.getValue().getFirst();
        assertEquals(ResultClassification.ABOVE_RANGE, classified.classification());
        assertEquals(ClassificationReason.VALUE_ABOVE_MAXIMUM, classified.classificationReason());
        assertEquals(Boolean.FALSE, classified.referenceRange().maximumInclusive());
    }

    @Test
    void confirmingAssociatesResultsWithOneReliableBiomarkerMatch() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> results = List.of(result(0, "Glucemia"));
        BloodAnalysis confirmed = confirmedAnalysis(pending, date, results);
        BiomarkerDefinition glucose = new BiomarkerDefinition(
                "GLUCOSE_SERUM_PLASMA", "Glucosa", "http://loinc.org", "2345-7", "2.83",
                "Glucose [Mass/volume] in Serum or Plasma", "MCnc", "Ser/Plas", "Qn", null, true,
                List.of("Glucemia"), List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(pending));
        when(dao.confirmPending(7L, 11L, 0L, date, results)).thenReturn(Optional.of(confirmed));
        when(catalog.findActiveByNormalizedAlias("GLUCEMIA")).thenReturn(List.of(glucose));
        BiomarkerAssociation expected = BiomarkerAssociation.matched(
                AssociationReason.EXACT_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA");
        when(catalog.updateResultAssociation(7L, 31L, expected)).thenReturn(true);

        Optional<BloodAnalysis> response = service(dao, NO_EXTRACTION, catalog)
                .confirm(7L, 11L, 0L, date, results);

        assertEquals(expected, response.orElseThrow().results().getFirst().association());
        verify(catalog).updateResultAssociation(7L, 31L, expected);
    }

    @Test
    void confirmingPreservesOriginalResultDataWhenAssociatingABiomarker() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        LocalDate date = LocalDate.of(2026, 10, 12);
        ReferenceRange originalRange = new ReferenceRange("70,0", "100,0", "70,0 - 100,0 mg/dl");
        NewAnalysisResult original = new NewAnalysisResult(
                0, "  Glucemia (1):  ", "92,5", AnalysisValueType.NUMERIC, "mg/dl", originalRange,
                ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE);
        List<NewAnalysisResult> results = List.of(original);
        BloodAnalysis confirmed = confirmedAnalysis(pending, date, results);
        BiomarkerDefinition glucose = new BiomarkerDefinition(
                "GLUCOSE_SERUM_PLASMA", "Glucosa", "http://loinc.org", "2345-7", "2.83",
                "Glucose [Mass/volume] in Serum or Plasma", "MCnc", "Ser/Plas", "Qn", null, true,
                List.of("Glucemia"), List.of(new BiomarkerUnit("mg/dl", "mg/dL", "mg/dL")));
        BiomarkerAssociation expected = BiomarkerAssociation.matched(
                AssociationReason.NORMALIZED_ALIAS_AND_UNIT, "GLUCOSE_SERUM_PLASMA");
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(pending));
        when(dao.confirmPending(7L, 11L, 0L, date, results)).thenReturn(Optional.of(confirmed));
        when(catalog.findActiveByNormalizedAlias("GLUCEMIA")).thenReturn(List.of(glucose));
        when(catalog.updateResultAssociation(7L, 31L, expected)).thenReturn(true);

        AnalysisResult associated = service(dao, NO_EXTRACTION, catalog)
                .confirm(7L, 11L, 0L, date, results)
                .orElseThrow()
                .results()
                .getFirst();

        assertEquals("  Glucemia (1):  ", associated.originalName());
        assertEquals("92,5", associated.value());
        assertEquals("mg/dl", associated.unit());
        assertEquals(originalRange, associated.referenceRange());
        assertEquals(expected, associated.association());
        verify(catalog).updateResultAssociation(7L, 31L, expected);
    }

    @Test
    void confirmingPersistsAmbiguityWithoutChoosingABiomarker() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BiomarkerCatalogDao catalog = mock(BiomarkerCatalogDao.class);
        BloodAnalysis pending = persistedAnalysis(validRequest());
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> results = List.of(result(0, "Glucemia"));
        BloodAnalysis confirmed = confirmedAnalysis(pending, date, results);
        BiomarkerDefinition glucose = new BiomarkerDefinition(
                "GLUCOSE_SERUM_PLASMA", "Glucosa", "http://loinc.org", "2345-7", "2.83",
                "Glucose [Mass/volume] in Serum or Plasma", "MCnc", "Ser/Plas", "Qn", null, true,
                List.of("Glucemia"), List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
        BiomarkerDefinition alternative = new BiomarkerDefinition(
                "OTHER_GLUCOSE", "Otra glucosa", "http://loinc.org", "9999-9", "2.83",
                "Other glucose term", "MCnc", "Ser/Plas", "Qn", null, true,
                List.of("Glucemia"), List.of(new BiomarkerUnit("mg/dL", "mg/dL", "mg/dL")));
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(pending));
        when(dao.confirmPending(7L, 11L, 0L, date, results)).thenReturn(Optional.of(confirmed));
        when(catalog.findActiveByNormalizedAlias("GLUCEMIA")).thenReturn(List.of(alternative, glucose));
        BiomarkerAssociation expected = BiomarkerAssociation.ambiguous(
                AssociationReason.MULTIPLE_CATALOG_MATCHES,
                List.of("GLUCOSE_SERUM_PLASMA", "OTHER_GLUCOSE"));

        Optional<BloodAnalysis> response = service(dao, NO_EXTRACTION, catalog)
                .confirm(7L, 11L, 0L, date, results);

        assertEquals(expected, response.orElseThrow().results().getFirst().association());
        verify(catalog).updateResultAssociation(7L, 31L, expected);
    }

    @Test
    void missingAnalysisDoesNotReachConfirmation() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> results = List.of(result(0, "Glucosa"));
        when(dao.findById(7L, 99L)).thenReturn(Optional.empty());

        Optional<BloodAnalysis> response = service(dao, NO_EXTRACTION)
                .confirm(7L, 99L, 0L, date, results);

        assertEquals(Optional.empty(), response);
        verify(dao).findById(7L, 99L);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void retryingSameConfirmationReturnsConfirmedAnalysisWithoutWritingAgain() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> results = List.of(result(0, "Glucosa"));
        BloodAnalysis confirmed = confirmedAnalysis(persistedAnalysis(validRequest()), date, results);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(confirmed));

        Optional<BloodAnalysis> response = service(dao, NO_EXTRACTION)
                .confirm(7L, 11L, 0L, date, results);

        assertEquals(Optional.of(confirmed), response);
        verify(dao, never()).confirmPending(anyLong(), anyLong(), anyLong(), any(), any());
    }

    @Test
    void retryingConfirmationWithDifferentDataIsRejected() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LocalDate confirmedDate = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> results = List.of(result(0, "Glucosa"));
        BloodAnalysis confirmed = confirmedAnalysis(persistedAnalysis(validRequest()), confirmedDate, results);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(confirmed));

        assertThrows(IllegalStateException.class, () -> service(dao, NO_EXTRACTION)
                .confirm(7L, 11L, 0L, confirmedDate.plusDays(1), results));

        verify(dao, never()).confirmPending(anyLong(), anyLong(), anyLong(), any(), any());
    }

    @Test
    void concurrentSameConfirmationReturnsAnalysisCreatedByOtherRequest() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> results = List.of(result(0, "Glucosa"));
        BloodAnalysis pending = persistedAnalysis(validRequest());
        BloodAnalysis confirmed = confirmedAnalysis(pending, date, results);
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(pending), Optional.of(confirmed));
        when(dao.confirmPending(7L, 11L, 0L, date, results)).thenReturn(Optional.empty());

        Optional<BloodAnalysis> response = service(dao, NO_EXTRACTION)
                .confirm(7L, 11L, 0L, date, results);

        assertEquals(Optional.of(confirmed), response);
        verify(dao).confirmPending(7L, 11L, 0L, date, results);
    }

    @Test
    void invalidConfirmationDoesNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = service(dao, NO_EXTRACTION);
        LocalDate date = LocalDate.of(2026, 10, 12);
        List<NewAnalysisResult> duplicates = List.of(result(0, "Glucosa"), result(0, "Hemoglobina"));
        List<NewAnalysisResult> missingName = List.of(result(0, " "));
        List<NewAnalysisResult> missingValue = List.of(new NewAnalysisResult(0, "Glucosa", null,
                AnalysisValueType.UNKNOWN, null, null, ResultClassification.UNCLASSIFIED));

        assertThrows(IllegalArgumentException.class,
                () -> service.confirm(7L, 11L, 0L, null, List.of(result(0, "Glucosa"))));
        assertThrows(IllegalArgumentException.class, () -> service.confirm(7L, 11L, 0L, date, null));
        assertThrows(IllegalArgumentException.class, () -> service.confirm(7L, 11L, 0L, date, List.of()));
        assertThrows(IllegalArgumentException.class, () -> service.confirm(7L, 11L, 0L, date, duplicates));
        assertThrows(IllegalArgumentException.class, () -> service.confirm(7L, 11L, 0L, date, missingName));
        assertThrows(IllegalArgumentException.class, () -> service.confirm(7L, 11L, 0L, date, missingValue));
        assertThrows(IllegalArgumentException.class,
                () -> service.confirm(0, 11L, 0L, date, List.of(result(0, "Glucosa"))));

        verifyNoInteractions(dao);
    }

    private static NewBloodAnalysis validRequest() {
        return requestWith(UUID.randomUUID(), TestPdfs.onePage());
    }

    private static BloodAnalysisServiceImpl service(BloodAnalysisDao dao, LabReportExtractor extractor) {
        return service(dao, extractor, mock(BiomarkerCatalogDao.class));
    }

    private static BloodAnalysisServiceImpl service(BloodAnalysisDao dao, LabReportExtractor extractor,
                                                     BiomarkerCatalogDao catalog) {
        when(catalog.updateResultAssociation(anyLong(), anyLong(), any())).thenReturn(true);
        return new BloodAnalysisServiceImpl(dao, (document, extract) -> {
            PdfDocumentValidator.validate(document);
            return extract ? extractor.extract(document.content()) : ExtractedAnalysis.failed();
        }, new BiomarkerMatcher(catalog), catalog, CLOCK);
    }

    private static NewBloodAnalysis requestWith(UUID idempotencyKey, byte[] pdf) {
        return new NewBloodAnalysis(idempotencyKey,
                new NewAnalysisDocument("analysis.pdf", "application/pdf", pdf),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED,
                List.of(result(0, "Glucosa")));
    }

    private static NewAnalysisResult result(int position, String name) {
        return new NewAnalysisResult(position, name, "92", AnalysisValueType.NUMERIC,
                "mg/dL", null, ResultClassification.UNCLASSIFIED,
                ClassificationReason.MISSING_REFERENCE_RANGE);
    }

    private static PendingAnalysisResultUpdate update(Long id, int position, String name, String value,
                                                       AnalysisValueType valueType, String unit,
                                                       ReferenceRange range) {
        return new PendingAnalysisResultUpdate(id, position, name, value, valueType, unit, range,
                ResultClassification.UNCLASSIFIED);
    }

    private static BloodAnalysis persistedAnalysis(NewBloodAnalysis request) {
        Instant now = Instant.parse("2026-10-12T12:00:00Z");
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(21L, "analysis.pdf", "application/pdf",
                request.document().sizeBytes(), request.document().sha256(), now);
        return new BloodAnalysis(11L, 7L, document, AnalysisStatus.PENDING_REVIEW,
                ExtractionStatus.COMPLETED, LocalDate.of(2026, 10, 10), List.of(), List.of(), now, now, null);
    }

    private static BloodAnalysis confirmedAnalysis(long id, LocalDate analysisDate) {
        Instant now = Instant.parse("2026-10-12T12:00:00Z");
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(
                id + 10, "analysis.pdf", "application/pdf", 3L, "hash", now);
        return new BloodAnalysis(id, 7L, document, AnalysisStatus.CONFIRMED,
                ExtractionStatus.COMPLETED, analysisDate, List.of(), List.of(), now, now, now);
    }

    private static BloodAnalysis confirmedAnalysis(BloodAnalysis pending, LocalDate analysisDate,
                                                    List<NewAnalysisResult> requestedResults) {
        List<AnalysisResult> results = requestedResults.stream()
                .map(result -> new AnalysisResult(result.position() + 31L, pending.id(), result.position(),
                        result.originalName(), result.value(), result.valueType(), result.unit(),
                        result.referenceRange(), result.classification(), result.classificationReason(),
                        BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH)))
                .toList();
        return new BloodAnalysis(pending.id(), pending.patientId(), pending.document(), AnalysisStatus.CONFIRMED,
                pending.extractionStatus(), analysisDate, results, List.of(), pending.createdAt(), pending.updatedAt(),
                Instant.parse("2026-10-12T13:00:00Z"));
    }
}
