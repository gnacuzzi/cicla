package ar.edu.itba.cicla.model.analysis;

import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;

/** Límites por documento y por etapa; sin dependencias de configuración o PDFBox. */
public record PdfProcessingLimits(int maxPages, int maxCharacters, int maxFragments,
                                  int maxCells, int maxRows, int maxResults) {
    public static final PdfProcessingLimits DEFAULT = new PdfProcessingLimits(
            50, 250_000, 20_000, 40_000, 10_000, 2_000);

    public PdfProcessingLimits {
        if (maxPages <= 0 || maxCharacters <= 0 || maxFragments <= 0
                || maxCells <= 0 || maxRows <= 0 || maxResults <= 0) {
            throw new IllegalArgumentException("PDF processing limits must be positive");
        }
    }

    public static void requireWithin(long count, int maximum) {
        if (count > maximum) {
            throw new InvalidAnalysisDocumentException(DocumentRejectionReason.PDF_PROCESSING_LIMIT_EXCEEDED,
                    "El PDF supera los límites de procesamiento. Elegí un documento más corto o con menos contenido.");
        }
    }
}
