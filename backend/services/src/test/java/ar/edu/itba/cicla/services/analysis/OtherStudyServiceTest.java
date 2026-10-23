package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.services.study.OtherStudyServiceImpl;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import static org.mockito.ArgumentMatchers.*;

class OtherStudyServiceTest {
    private final OtherStudyDao dao = mock(OtherStudyDao.class);
    private final OtherStudyServiceImpl service = new OtherStudyServiceImpl(dao);
    private final UUID key = UUID.randomUUID();
    private final NewAnalysisDocument document = new NewAnalysisDocument("ecografia.pdf", "application/pdf", TestPdfs.onePage());

    @Test
    void uploadsWithoutExtractingResults() {
        var saved = saved(document.sha256());
        when(dao.create(eq(1L), any())).thenReturn(saved);
        assertSame(saved, service.upload(1L, key, document));
        verify(dao).create(1L, new NewOtherStudy(key, document));
    }

    @Test
    void retryReturnsOriginalWithoutCreatingAnotherDocument() {
        var saved = saved(document.sha256());
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(saved));
        assertSame(saved, service.upload(1L, key, document));
        verify(dao, never()).create(anyLong(), any());
    }

    @Test
    void rejectsKeyReusedWithDifferentContent() {
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(saved("different")));
        assertThrows(IdempotencyKeyReusedException.class, () -> service.upload(1L, key, document));
        verify(dao, never()).create(anyLong(), any());
    }

    @Test
    void concurrentRetryReturnsOriginalAfterDaoRollback() {
        var saved = saved(document.sha256());
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.empty(), Optional.of(saved));
        when(dao.create(eq(1L), any())).thenThrow(new DuplicateIdempotencyKeyException());
        assertSame(saved, service.upload(1L, key, document));
    }

    @Test
    void concurrentDifferentFileIsRejected() {
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.empty(), Optional.of(saved("different")));
        when(dao.create(eq(1L), any())).thenThrow(new DuplicateIdempotencyKeyException());
        assertThrows(IdempotencyKeyReusedException.class, () -> service.upload(1L, key, document));
    }

    @ParameterizedTest
    @MethodSource("invalidDocuments")
    void rejectsInvalidDocumentsBeforePersistence(NewAnalysisDocument invalid) {
        assertThrows(InvalidAnalysisDocumentException.class, () -> service.upload(1L, key, invalid));
        verifyNoInteractions(dao);
    }

    static Stream<NewAnalysisDocument> invalidDocuments() {
        return Stream.of(
                new NewAnalysisDocument("imagen.png", "image/png", TestPdfs.onePage()),
                new NewAnalysisDocument("vacio.pdf", "application/pdf", new byte[0]),
                new NewAnalysisDocument("grande.pdf", "application/pdf", new byte[10485761]),
                new NewAnalysisDocument("corrupto.pdf", "application/pdf", "%PDF-damaged".getBytes(java.nio.charset.StandardCharsets.UTF_8)),
                new NewAnalysisDocument("sin-paginas.pdf", "application/pdf", TestPdfs.withoutPages()),
                new NewAnalysisDocument("protegido.pdf", "application/pdf", TestPdfs.requiringPassword()));
    }

    @Test
    void rejectsInvalidNameAndPatient() {
        assertThrows(IllegalArgumentException.class, () -> service.upload(0L, key, document));
        assertThrows(IllegalArgumentException.class, () -> service.upload(1L, key,
                new NewAnalysisDocument("x".repeat(252) + ".pdf", "application/pdf", document.content())));
        verifyNoInteractions(dao);
    }

    @Test
    void scopesListAndDocumentQueriesToPatient() {
        var studies = java.util.List.of(saved(document.sha256()));
        when(dao.findByPatientId(1L)).thenReturn(studies);
        assertSame(studies, service.findByPatientId(1L));
        assertTrue(service.findDocumentByStudyId(1L, 5L).isEmpty());
        verify(dao).findDocumentByStudyId(1L, 5L);
        assertThrows(IllegalArgumentException.class, () -> service.findByPatientId(0L));
        assertThrows(IllegalArgumentException.class, () -> service.findDocumentByStudyId(1L, 0L));
    }

    private OtherStudy saved(String hash) {
        return new OtherStudy(5L, 1L, document.fileName(),
                new AnalysisDocumentMetadata(9L, document.fileName(), "application/pdf", document.sizeBytes(), hash, Instant.now()), Instant.now());
    }
}
