package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.Locale;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.encryption.InvalidPasswordException;

/** Validación compartida de PDFs para análisis de sangre y otros estudios. */
public final class PdfDocumentValidator {
    private static final String PDF_CONTENT_TYPE = "application/pdf";
    private static final byte[] PDF_SIGNATURE = "%PDF-".getBytes(StandardCharsets.US_ASCII);

    private PdfDocumentValidator() {}

    public static void validate(NewAnalysisDocument document) {
        validate(document, PdfProcessingLimits.DEFAULT);
    }

    public static void validate(NewAnalysisDocument document, PdfProcessingLimits limits) {
        validateHeaders(document);
        requireReadable(document.content(), limits);
    }

    /** Comprobaciones baratas, sin abrir PDFBox en la JVM del backend. */
    public static void validateHeaders(NewAnalysisDocument document) {
        if (!document.fileName().toLowerCase(Locale.ROOT).endsWith(".pdf")
                || !PDF_CONTENT_TYPE.equalsIgnoreCase(document.contentType())) {
            throw rejection(DocumentRejectionReason.UNSUPPORTED_DOCUMENT_TYPE, "El archivo debe ser un PDF.");
        }
        if (document.sizeBytes() == 0) {
            throw rejection(DocumentRejectionReason.INVALID_PDF, "El PDF está vacío.");
        }
        if (document.sizeBytes() > ValidationLimits.ANALYSIS_DOCUMENT_MAX_BYTES) {
            throw rejection(DocumentRejectionReason.DOCUMENT_TOO_LARGE, "El PDF no puede superar los 10 MB.");
        }
        byte[] content = document.content();
        if (!hasPdfSignature(content)) {
            throw rejection(DocumentRejectionReason.UNSUPPORTED_DOCUMENT_TYPE, "El archivo debe ser un PDF.");
        }
    }

    private static boolean hasPdfSignature(byte[] content) {
        return content.length >= PDF_SIGNATURE.length
                && Arrays.equals(content, 0, PDF_SIGNATURE.length, PDF_SIGNATURE, 0, PDF_SIGNATURE.length);
    }

    // Los PDFs con contraseña solo de propietario se abren sin pedirla, por lo que se aceptan.
    private static void requireReadable(byte[] content, PdfProcessingLimits limits) {
        try (PDDocument pdf = Loader.loadPDF(content)) {
            int pages = 0;
            for (var page : pdf.getPages()) {
                PdfProcessingLimits.requireWithin(++pages, limits.maxPages());
            }
            if (pages == 0) {
                throw rejection(DocumentRejectionReason.INVALID_PDF, "El PDF no tiene páginas.");
            }
        } catch (InvalidPasswordException exception) {
            throw rejection(DocumentRejectionReason.PASSWORD_PROTECTED_PDF, "El PDF está protegido con contraseña.");
        } catch (IOException exception) {
            throw rejection(DocumentRejectionReason.INVALID_PDF, "El PDF está dañado o no se puede leer.");
        }
    }

    private static InvalidAnalysisDocumentException rejection(DocumentRejectionReason reason, String message) {
        return new InvalidAnalysisDocumentException(reason, message);
    }
}
