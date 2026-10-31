package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.util.List;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.cos.COSName;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.function.Executable;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mockStatic;

class PdfProcessingLimitsTest {
    private static final Clock CLOCK = Clock.systemUTC();
    private static PdfProcessingBudget budget(int pages, int chars, int fragments, int cells, int rows, int results) {
        return new PdfProcessingBudget(new PdfProcessingLimits(pages, chars, fragments, cells, rows, results));
    }
    private static NewAnalysisDocument upload(byte[] pdf) {
        return new NewAnalysisDocument("synthetic.pdf", "application/pdf", pdf);
    }

    @Test void pagesAcceptExactLimitAndRejectOneMoreInValidationAndExtraction() throws Exception {
        byte[] pdf = pdf(2, "A");
        var exact = budget(2, 1000, 100, 100, 100, 100).limits;
        assertDoesNotThrow(() -> PdfDocumentValidator.validate(upload(pdf), exact));
        assertDoesNotThrow(() -> new PdfLabReportExtractor(CLOCK, exact).extract(pdf));
        rejected(() -> PdfDocumentValidator.validate(upload(pdf), budget(1, 1000, 100, 100, 100, 100).limits));
        rejected(() -> new PdfLabReportExtractor(CLOCK, budget(1, 1000, 100, 100, 100, 100).limits).extract(pdf));
    }

    @Test void charactersAreBoundedBeforePdfboxRetainsTheWholePage() throws Exception {
        byte[] pdf = pdf(1, "ABCD");
        assertEquals("ABCD", PositionedTextReader.read(pdf, budget(10, 4, 100, 100, 100, 100)).getFirst().text());
        rejected(() -> PositionedTextReader.read(pdf, budget(10, 3, 100, 100, 100, 100)));
        // PDF pequeño en bytes, expandido en texto denso: el límite corta durante los glifos.
        rejected(() -> PositionedTextReader.read(pdf(1, "A".repeat(5000)), budget(10, 1000, 100, 100, 100, 100)));
    }

    @Test void expandedLigaturesAreBoundedEvenWhenDecodedGlyphsFit() throws Exception {
        byte[] pdf;
        try (var document = new PDDocument(); var output = new ByteArrayOutputStream()) {
            var page = new PDPage();
            document.addPage(page);
            var font = new PDType1Font(Standard14Fonts.FontName.HELVETICA);
            var unicode = document.getDocument().createCOSStream();
            try (var stream = unicode.createOutputStream()) {
                // Un solo glifo se decodifica como ligadura ﬁ y se reconstruye como dos caracteres "fi".
                stream.write("""
                        /CIDInit /ProcSet findresource begin
                        12 dict begin begincmap
                        /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def
                        /CMapName /SyntheticLigature def /CMapType 2 def
                        1 begincodespacerange <00> <FF> endcodespacerange
                        1 beginbfchar <41> <FB01> endbfchar
                        endcmap CMapName currentdict /CMap defineresource pop end end
                        """.getBytes(StandardCharsets.US_ASCII));
            }
            font.getCOSObject().setItem(COSName.TO_UNICODE, unicode);
            try (var content = new PDPageContentStream(document, page)) {
                content.beginText();
                content.setFont(font, 8);
                content.newLineAtOffset(30, 750);
                content.showText("A");
                content.endText();
            }
            document.save(output);
            pdf = output.toByteArray();
        }
        var fragments = PositionedTextReader.read(pdf, budget(10, 2, 100, 100, 100, 100));
        assertEquals(1, fragments.size());
        assertEquals("fi", fragments.getFirst().text());
        rejected(() -> PositionedTextReader.read(pdf, budget(10, 1, 100, 100, 100, 100)));
    }

    @Test void fragmentsAreCheckedBeforeAppendingTheNextRun() throws Exception {
        byte[] pdf = pdf(1, "A", "B");
        assertEquals(2, PositionedTextReader.read(pdf, budget(10, 1000, 2, 100, 100, 100)).size());
        rejected(() -> PositionedTextReader.read(pdf, budget(10, 1000, 1, 100, 100, 100)));
    }

    @Test void expandedClassifierCellsHaveTheirOwnBudget() {
        var fragments = List.of(new PositionedTextReader.Fragment(1, "12 mg/dl", 10, 100, 20, 10, false));
        assertEquals(2, FragmentClassifier.classify(fragments, budget(10, 1000, 10, 2, 100, 100)).size());
        rejected(() -> FragmentClassifier.classify(fragments, budget(10, 1000, 10, 1, 100, 100)));
    }

    @Test void allInputRowsCountEvenWhenTheyAreNotResults() throws Exception {
        var cells = FragmentClassifier.classify(PositionedTextReader.read(pdf(1, "Título", "Nota")));
        assertTrue(RowAssembler.assemble(cells, budget(10, 1000, 100, 100, 2, 100)).isEmpty());
        rejected(() -> RowAssembler.assemble(cells, budget(10, 1000, 100, 100, 1, 100)));
    }

    @Test void resultOverflowRejectsInsteadOfReturningATruncatedAnalysis() {
        var fixture = LabReportFixtures.THYROID_PANEL;
        int count = fixture.expectedResults().size();
        var exact = new PdfProcessingLimits(10, 100_000, 10_000, 20_000, 5000, count);
        assertEquals(count, new PdfLabReportExtractor(CLOCK, exact).extract(fixture.content()).results().size());
        var below = new PdfProcessingLimits(10, 100_000, 10_000, 20_000, 5000, count - 1);
        rejected(() -> new PdfLabReportExtractor(CLOCK, below).extract(fixture.content()));
    }

    @ParameterizedTest @ValueSource(booleans = {true, false})
    void readerClosesTheLoadedDocumentOnSuccessAndRejection(boolean reject) throws Exception {
        byte[] pdf = pdf(1, "ABCD");
        PDDocument loaded = Loader.loadPDF(pdf);
        try (var loader = mockStatic(Loader.class)) {
            loader.when(() -> Loader.loadPDF(any(byte[].class))).thenReturn(loaded);
            var limits = budget(10, reject ? 3 : 4, 100, 100, 100, 100);
            if (reject) rejected(() -> PositionedTextReader.read(pdf, limits));
            else assertDoesNotThrow(() -> PositionedTextReader.read(pdf, limits));
            assertTrue(loaded.getDocument().isClosed());
        } finally {
            if (!loaded.getDocument().isClosed()) loaded.close();
        }
    }

    @ParameterizedTest @ValueSource(booleans = {true, false})
    void validatorClosesTheLoadedDocumentOnSuccessAndRejection(boolean reject) throws Exception {
        byte[] pdf = pdf(2, "A");
        PDDocument loaded = Loader.loadPDF(pdf);
        try (var loader = mockStatic(Loader.class)) {
            loader.when(() -> Loader.loadPDF(any(byte[].class))).thenReturn(loaded);
            var limits = budget(reject ? 1 : 2, 1000, 100, 100, 100, 100).limits;
            if (reject) rejected(() -> PdfDocumentValidator.validate(upload(pdf), limits));
            else assertDoesNotThrow(() -> PdfDocumentValidator.validate(upload(pdf), limits));
            assertTrue(loaded.getDocument().isClosed());
        } finally {
            if (!loaded.getDocument().isClosed()) loaded.close();
        }
    }

    private static void rejected(Executable processing) {
        var error = assertThrows(InvalidAnalysisDocumentException.class, processing);
        assertEquals(DocumentRejectionReason.PDF_PROCESSING_LIMIT_EXCEEDED, error.reason());
    }

    private static byte[] pdf(int pages, String... lines) throws IOException {
        try (var document = new PDDocument(); var output = new ByteArrayOutputStream()) {
            var font = new PDType1Font(Standard14Fonts.FontName.HELVETICA);
            for (int i = 0; i < pages; i++) {
                var page = new PDPage();
                document.addPage(page);
                try (var content = new PDPageContentStream(document, page)) {
                    content.beginText();
                    content.setFont(font, 8);
                    content.newLineAtOffset(30, 750);
                    for (String line : lines) {
                        content.showText(line);
                        content.newLineAtOffset(0, -15);
                    }
                    content.endText();
                }
            }
            document.save(output);
            return output.toByteArray();
        }
    }
}
