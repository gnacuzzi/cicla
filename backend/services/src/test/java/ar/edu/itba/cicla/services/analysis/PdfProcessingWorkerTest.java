package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import java.time.Clock;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import org.junit.jupiter.api.Test;

class PdfProcessingWorkerTest {
    private static PdfWorkerProtocol.Request request(byte[] bytes) {
        return new PdfWorkerProtocol.Request(new NewAnalysisDocument("synthetic.pdf", "application/pdf", bytes),
                true, PdfProcessingLimits.DEFAULT, Clock.systemUTC());
    }

    @Test void ordinaryExtractionFailureAfterFullValidationStillAllowsManualReview() {
        var request = request(TestPdfs.onePage());
        LabReportExtractor broken = pdf -> { throw new IllegalStateException("synthetic-extraction-failure"); };

        var result = PdfProcessingWorker.process(request, broken);

        assertEquals(ExtractionStatus.FAILED, result.status());
        assertTrue(result.results().isEmpty());
    }

    @Test void protectedDocumentIsRejectedBeforeTheExtractionFallbackCanRun() {
        var extractor = mock(LabReportExtractor.class);

        var error = assertThrows(InvalidAnalysisDocumentException.class,
                () -> PdfProcessingWorker.process(request(TestPdfs.requiringPassword()), extractor));

        assertEquals(DocumentRejectionReason.PASSWORD_PROTECTED_PDF, error.reason());
        verifyNoInteractions(extractor);
    }
}
