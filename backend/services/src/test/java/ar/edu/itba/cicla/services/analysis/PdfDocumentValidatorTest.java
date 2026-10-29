package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class PdfDocumentValidatorTest {
    @Test
    void acceptsReadablePdf() {
        assertDoesNotThrow(() -> PdfDocumentValidator.validate(pdf("laboratorio.pdf", TestPdfs.onePage())));
        assertDoesNotThrow(() -> PdfDocumentValidator.validate(pdf("LABORATORIO.PDF", TestPdfs.onePage())));
    }

    @Test
    void acceptsPdfProtectedOnlyWithOwnerPassword() {
        assertDoesNotThrow(() -> PdfDocumentValidator.validate(pdf("laboratorio.pdf", TestPdfs.withOwnerPasswordOnly())));
    }

    @Test
    void rejectsOtherExtensionsAndContentTypes() {
        assertRejected(DocumentRejectionReason.UNSUPPORTED_DOCUMENT_TYPE,
                pdf("laboratorio.png", TestPdfs.onePage()));
        assertRejected(DocumentRejectionReason.UNSUPPORTED_DOCUMENT_TYPE,
                new NewAnalysisDocument("laboratorio.pdf", "image/png", TestPdfs.onePage()));
    }

    @Test
    void rejectsFileWithoutPdfSignatureEvenIfNamedAsPdf() {
        assertRejected(DocumentRejectionReason.UNSUPPORTED_DOCUMENT_TYPE,
                pdf("laboratorio.pdf", "no soy un pdf".getBytes(StandardCharsets.UTF_8)));
    }

    @Test
    void rejectsEmptyCorruptOrPagelessPdf() {
        assertRejected(DocumentRejectionReason.INVALID_PDF, pdf("vacio.pdf", new byte[0]));
        assertRejected(DocumentRejectionReason.INVALID_PDF,
                pdf("corrupto.pdf", "%PDF-1.7 contenido dañado".getBytes(StandardCharsets.UTF_8)));
        assertRejected(DocumentRejectionReason.INVALID_PDF, pdf("sin-paginas.pdf", TestPdfs.withoutPages()));
    }

    @Test
    void rejectsPdfLargerThanTenMebibytes() {
        byte[] large = Arrays.copyOf(TestPdfs.onePage(), ValidationLimits.ANALYSIS_DOCUMENT_MAX_BYTES + 1);
        assertRejected(DocumentRejectionReason.DOCUMENT_TOO_LARGE, pdf("grande.pdf", large));
    }

    @Test
    void rejectsPdfThatRequiresPassword() {
        assertRejected(DocumentRejectionReason.PASSWORD_PROTECTED_PDF,
                pdf("protegido.pdf", TestPdfs.requiringPassword()));
    }

    private static NewAnalysisDocument pdf(String fileName, byte[] content) {
        return new NewAnalysisDocument(fileName, "application/pdf", content);
    }

    private static void assertRejected(DocumentRejectionReason reason, NewAnalysisDocument document) {
        var exception = assertThrows(InvalidAnalysisDocumentException.class,
                () -> PdfDocumentValidator.validate(document));
        assertEquals(reason, exception.reason());
    }
}
