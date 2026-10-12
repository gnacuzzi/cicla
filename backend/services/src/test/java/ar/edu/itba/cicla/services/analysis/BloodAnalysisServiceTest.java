package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class BloodAnalysisServiceTest {
    @Test
    void createsPendingAnalysisAssociatedWithAuthenticatedPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        NewBloodAnalysis request = validRequest();
        BloodAnalysis created = persistedAnalysis();
        when(dao.createPending(7L, request)).thenReturn(created);

        BloodAnalysis result = new BloodAnalysisServiceImpl(dao).createPending(7L, request);

        assertSame(created, result);
        verify(dao).createPending(7L, request);
    }

    @Test
    void readsAnalysisAndDocumentScopedToPatient() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis analysis = persistedAnalysis();
        AnalysisDocument document = new AnalysisDocument(analysis.document(), new byte[]{1, 2, 3});
        when(dao.findById(7L, 11L)).thenReturn(Optional.of(analysis));
        when(dao.findDocumentByAnalysisId(7L, 11L)).thenReturn(Optional.of(document));
        BloodAnalysisServiceImpl service = new BloodAnalysisServiceImpl(dao);

        assertEquals(Optional.of(analysis), service.findById(7L, 11L));
        assertEquals(Optional.of(document), service.findDocumentByAnalysisId(7L, 11L));

        verify(dao).findById(7L, 11L);
        verify(dao).findDocumentByAnalysisId(7L, 11L);
    }

    @Test
    void invalidIdentifiersDoNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = new BloodAnalysisServiceImpl(dao);

        assertThrows(IllegalArgumentException.class, () -> service.createPending(0, validRequest()));
        assertThrows(IllegalArgumentException.class, () -> service.listConfirmed(0));
        assertThrows(IllegalArgumentException.class, () -> service.findById(7L, 0));
        assertThrows(IllegalArgumentException.class, () -> service.findDocumentByAnalysisId(-1, 11L));

        verifyNoInteractions(dao);
    }

    @Test
    void listsConfirmedAnalysesInPersistenceOrderUsingPatientScope() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysis newest = confirmedAnalysis(12L, LocalDate.of(2026, 10, 11));
        BloodAnalysis oldest = confirmedAnalysis(11L, LocalDate.of(2026, 9, 1));
        when(dao.findConfirmedByPatientId(7L)).thenReturn(List.of(newest, oldest));

        List<BloodAnalysis> result = new BloodAnalysisServiceImpl(dao).listConfirmed(7L);

        assertEquals(List.of(newest, oldest), result);
        assertThrows(UnsupportedOperationException.class, () -> result.add(persistedAnalysis()));
        verify(dao).findConfirmedByPatientId(7L);
    }

    @Test
    void invalidDocumentDoesNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = new BloodAnalysisServiceImpl(dao);
        NewBloodAnalysis request = new NewBloodAnalysis(
                new NewAnalysisDocument("analysis.txt", "text/plain", new byte[]{1}),
                LocalDate.of(2026, 10, 10), ExtractionStatus.FAILED, List.of());

        assertThrows(IllegalArgumentException.class, () -> service.createPending(7L, request));

        verifyNoInteractions(dao);
    }

    @Test
    void duplicatedResultPositionsDoNotReachPersistence() {
        BloodAnalysisDao dao = mock(BloodAnalysisDao.class);
        BloodAnalysisServiceImpl service = new BloodAnalysisServiceImpl(dao);
        NewAnalysisResult first = result(0, "Glucosa");
        NewAnalysisResult second = result(0, "Hemoglobina");
        NewBloodAnalysis request = new NewBloodAnalysis(
                new NewAnalysisDocument("analysis.pdf", "application/pdf", new byte[]{1}),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED, List.of(first, second));

        assertThrows(IllegalArgumentException.class, () -> service.createPending(7L, request));

        verifyNoInteractions(dao);
    }

    private static NewBloodAnalysis validRequest() {
        return new NewBloodAnalysis(
                new NewAnalysisDocument("analysis.pdf", "application/pdf", new byte[]{1, 2, 3}),
                LocalDate.of(2026, 10, 10), ExtractionStatus.COMPLETED,
                List.of(result(0, "Glucosa")));
    }

    private static NewAnalysisResult result(int position, String name) {
        return new NewAnalysisResult(position, name, "92", AnalysisValueType.NUMERIC,
                "mg/dL", null, ResultClassification.UNCLASSIFIED);
    }

    private static BloodAnalysis persistedAnalysis() {
        Instant now = Instant.parse("2026-10-12T12:00:00Z");
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(
                21L, "analysis.pdf", "application/pdf", 3L, "hash", now);
        return new BloodAnalysis(11L, 7L, document, AnalysisStatus.PENDING_REVIEW,
                ExtractionStatus.COMPLETED, LocalDate.of(2026, 10, 10), List.of(), now, now, null);
    }

    private static BloodAnalysis confirmedAnalysis(long id, LocalDate analysisDate) {
        Instant now = Instant.parse("2026-10-12T12:00:00Z");
        AnalysisDocumentMetadata document = new AnalysisDocumentMetadata(
                id + 10, "analysis.pdf", "application/pdf", 3L, "hash", now);
        return new BloodAnalysis(id, 7L, document, AnalysisStatus.CONFIRMED,
                ExtractionStatus.COMPLETED, analysisDate, List.of(), now, now, now);
    }
}
