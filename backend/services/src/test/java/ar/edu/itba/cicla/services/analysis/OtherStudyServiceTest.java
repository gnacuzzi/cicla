package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import ar.edu.itba.cicla.services.study.OtherStudyServiceImpl;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class OtherStudyServiceTest {
    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-10-29T12:00:00Z"), ZoneOffset.UTC);
    private static final LocalDate STUDY_DATE = LocalDate.of(2026, 10, 10);
    private static final StudyCategory CATEGORY = StudyCategory.ULTRASOUND;

    private final OtherStudyDao dao = mock(OtherStudyDao.class);
    private final OtherStudyServiceImpl service = new OtherStudyServiceImpl(dao, CLOCK, (document, extract) -> {
        PdfDocumentValidator.validate(document);
        return ExtractedAnalysis.failed();
    }, mock(org.springframework.transaction.PlatformTransactionManager.class));
    private final UUID key = UUID.randomUUID();
    private final NewAnalysisDocument document = new NewAnalysisDocument("ecografia.pdf", "application/pdf", TestPdfs.onePage());

    @Test
    void deletesOnlyForTheRequestedPatientAndValidatesIds() {
        when(dao.deleteById(1L, 7L)).thenReturn(true);
        assertTrue(service.deleteById(1L, 7L));
        assertFalse(service.deleteById(2L, 7L));
        assertFalse(service.deleteById(1L, 8L));
        assertThrows(IllegalArgumentException.class, () -> service.deleteById(0L, 7L));
        assertThrows(IllegalArgumentException.class, () -> service.deleteById(1L, -1L));
        verify(dao).deleteById(1L, 7L);
        verify(dao, never()).deleteById(0L, 7L);
        verify(dao, never()).deleteById(1L, -1L);
    }

    @Test
    void uploadsWithoutExtractingResults() {
        var saved = saved(document.sha256());
        when(dao.create(eq(1L), any(), anyString())).thenReturn(saved);
        assertSame(saved, service.upload(1L, key, document, STUDY_DATE, CATEGORY));
        verify(dao).create(1L, new NewOtherStudy(key, document, STUDY_DATE, CATEGORY), document.fileName());
    }

    @Test
    void retryReturnsOriginalWithoutCreatingAnotherDocument() {
        when(dao.matchesUploadMetadata(1L, key, STUDY_DATE, CATEGORY)).thenReturn(true);
        var saved = saved(document.sha256());
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(saved));
        assertSame(saved, service.upload(1L, key, document, STUDY_DATE, CATEGORY));
        verify(dao, never()).create(anyLong(), any(), anyString());
        verify(dao, never()).nameExists(anyLong(), anyString(), anyLong());
    }

    @Test
    void retryRechecksAStudyDeletedAfterTheOptimisticLookup() {
        var original = saved(document.sha256());
        var recreated = new OtherStudy(6L, 1L, document.fileName(), original.document(),
                original.createdAt(), STUDY_DATE, CATEGORY);
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(original), Optional.empty(), Optional.empty());
        when(dao.create(1L, new NewOtherStudy(key, document, STUDY_DATE, CATEGORY), document.fileName()))
                .thenReturn(recreated);

        assertSame(recreated, service.upload(1L, key, document, STUDY_DATE, CATEGORY));

        verify(dao, times(2)).lockPatient(1L);
        verify(dao, never()).matchesUploadMetadata(anyLong(), any(), any(), any());
        verify(dao).create(1L, new NewOtherStudy(key, document, STUDY_DATE, CATEGORY), document.fileName());
    }

    @Test
    void rejectsKeyReusedWithDifferentContent() {
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(saved("different")));
        assertThrows(IdempotencyKeyReusedException.class, () -> service.upload(1L, key, document, STUDY_DATE, CATEGORY));
        verify(dao, never()).create(anyLong(), any(), anyString());
    }

    @Test
    void locksBeforeCheckingIdempotencyAndChoosingName() {
        when(dao.nameExists(1L, document.fileName(), 0L)).thenReturn(true);
        service.upload(1L, key, document, STUDY_DATE, CATEGORY);
        var order = inOrder(dao);
        order.verify(dao).lockPatient(1L);
        order.verify(dao).findByIdempotencyKey(1L, key);
        order.verify(dao).nameExists(1L, document.fileName(), 0L);
        order.verify(dao).nameExists(1L, document.fileName() + " (2)", 0L);
        order.verify(dao).create(1L, new NewOtherStudy(key, document, STUDY_DATE, CATEGORY),
                document.fileName() + " (2)");
    }

    @Test
    void rejectsDuplicateEditedNameBeforeWriting() {
        when(dao.findById(1L, 5L)).thenReturn(Optional.of(saved(document.sha256())));
        when(dao.nameExists(1L, "CONTROL", 5L)).thenReturn(true);
        assertThrows(DuplicateStudyNameException.class,
                () -> service.update(1L, 5L, "  CONTROL  ", STUDY_DATE, CATEGORY));
        var order = inOrder(dao);
        order.verify(dao).lockPatient(1L);
        order.verify(dao).findById(1L, 5L);
        order.verify(dao).nameExists(1L, "CONTROL", 5L);
        verify(dao, never()).update(anyLong(), anyLong(), any(), any(), any());
    }

    @Test
    void doesNotCheckNamesForMissingOrForeignStudy() {
        assertTrue(service.update(2L, 5L, "Control", STUDY_DATE, CATEGORY).isEmpty());
        verify(dao).lockPatient(2L);
        verify(dao, never()).nameExists(anyLong(), anyString(), anyLong());
        verify(dao, never()).update(anyLong(), anyLong(), any(), any(), any());
    }

    @ParameterizedTest
    @MethodSource("invalidDocuments")
    void rejectsInvalidDocumentsBeforePersistence(NewAnalysisDocument invalid) {
        assertThrows(InvalidAnalysisDocumentException.class, () -> service.upload(1L, key, invalid, STUDY_DATE, CATEGORY));
        verify(dao, never()).create(anyLong(), any(), anyString());
        verify(dao, never()).lockPatient(anyLong());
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
        assertThrows(IllegalArgumentException.class, () -> service.upload(0L, key, document, STUDY_DATE, CATEGORY));
        assertThrows(IllegalArgumentException.class, () -> service.upload(1L, key,
                new NewAnalysisDocument("x".repeat(252) + ".pdf", "application/pdf", document.content()), STUDY_DATE, CATEGORY));
        verifyNoInteractions(dao);
    }

    @Test
    void scopesStudyListDetailAndDocumentQueriesToPatient() {
        var study = saved(document.sha256());
        var studies = java.util.List.of(study);
        when(dao.findByPatientId(1L)).thenReturn(studies);
        when(dao.findById(1L, 5L)).thenReturn(Optional.of(study));
        assertSame(studies, service.findByPatientId(1L));
        assertSame(study, service.findById(1L, 5L).orElseThrow());
        assertTrue(service.findById(2L, 5L).isEmpty());
        assertTrue(service.findDocumentByStudyId(1L, 5L).isEmpty());
        verify(dao).findById(1L, 5L);
        verify(dao).findById(2L, 5L);
        verify(dao).findDocumentByStudyId(1L, 5L);
        assertThrows(IllegalArgumentException.class, () -> service.findByPatientId(0L));
        assertThrows(IllegalArgumentException.class, () -> service.findById(1L, 0L));
        assertThrows(IllegalArgumentException.class, () -> service.findDocumentByStudyId(1L, 0L));
    }

    @Test
    void requiresDateAndCategoryAndRejectsFutureDatesBeforeSaving() {
        assertThrows(IllegalArgumentException.class, () -> service.upload(1L, key, document, null, CATEGORY));
        assertThrows(IllegalArgumentException.class, () -> service.upload(1L, key, document, STUDY_DATE, null));
        assertThrows(IllegalArgumentException.class, () -> service.upload(1L, key, document,
                LocalDate.of(2026, 10, 30), CATEGORY));
        verifyNoInteractions(dao);
    }

    @Test
    void reusedKeyCannotChangeMetadata() {
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(saved(document.sha256())));
        assertThrows(IdempotencyKeyReusedException.class, () -> service.upload(1L, key, document,
                STUDY_DATE.minusDays(1), CATEGORY));
        assertThrows(IdempotencyKeyReusedException.class, () -> service.upload(1L, key, document,
                STUDY_DATE, StudyCategory.MRI));
        verify(dao, never()).create(anyLong(), any(), anyString());
    }

    @Test
    void editsOnlyOwnedStudyMetadataAndTrimsName() {
        var updated = saved(document.sha256());
        when(dao.findById(1L, 5L)).thenReturn(Optional.of(updated));
        when(dao.update(1L, 5L, "Ecografía de control", STUDY_DATE, CATEGORY)).thenReturn(Optional.of(updated));
        assertSame(updated, service.update(1L, 5L, "  Ecografía de control  ", STUDY_DATE, CATEGORY).orElseThrow());
        verify(dao).update(1L, 5L, "Ecografía de control", STUDY_DATE, CATEGORY);
        verify(dao, never()).create(anyLong(), any(), anyString());
        assertTrue(service.update(2L, 5L, "Control", STUDY_DATE, CATEGORY).isEmpty());
    }

    @Test
    void validatesEditedFieldsBeforePersistence() {
        for (String name : new String[]{null, "", "   ", "x".repeat(256)}) {
            assertThrows(IllegalArgumentException.class, () -> service.update(1L, 5L, name, STUDY_DATE, CATEGORY));
        }
        assertThrows(IllegalArgumentException.class, () -> service.update(1L, 5L, "Control", null, CATEGORY));
        assertThrows(IllegalArgumentException.class, () -> service.update(1L, 5L, "Control", STUDY_DATE, null));
        assertThrows(IllegalArgumentException.class, () -> service.update(1L, 5L, "Control",
                LocalDate.of(2026, 10, 30), CATEGORY));
        assertThrows(IllegalArgumentException.class, () -> service.update(0L, 5L, "Control", STUDY_DATE, CATEGORY));
        verifyNoInteractions(dao);
    }

    @Test
    void retryAfterAnEditReturnsCurrentStudyWithoutOverwritingTheCorrection() {
        var original = saved(document.sha256());
        var edited = new OtherStudy(original.id(), original.patientId(), "Nombre corregido", original.document(),
                original.createdAt(), STUDY_DATE.minusDays(1), StudyCategory.MRI);
        when(dao.findByIdempotencyKey(1L, key)).thenReturn(Optional.of(edited));
        when(dao.matchesUploadMetadata(1L, key, STUDY_DATE, CATEGORY)).thenReturn(true);
        assertSame(edited, service.upload(1L, key, document, STUDY_DATE, CATEGORY));
        assertThrows(IdempotencyKeyReusedException.class, () -> service.upload(1L, key, document,
                edited.studyDate(), edited.category()));
        verify(dao, never()).create(anyLong(), any(), anyString());
        verify(dao, never()).update(anyLong(), anyLong(), any(), any(), any());
    }

    private OtherStudy saved(String hash) {
        return new OtherStudy(5L, 1L, document.fileName(),
                new AnalysisDocumentMetadata(9L, document.fileName(), "application/pdf", document.sizeBytes(), hash, Instant.now()), Instant.now(), STUDY_DATE, CATEGORY);
    }
}
