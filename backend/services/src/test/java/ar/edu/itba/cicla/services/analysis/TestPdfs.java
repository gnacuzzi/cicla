package ar.edu.itba.cicla.services.analysis;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.UncheckedIOException;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.encryption.AccessPermission;
import org.apache.pdfbox.pdmodel.encryption.StandardProtectionPolicy;

/** Genera PDFs reales en memoria para no versionar archivos binarios de prueba. */
final class TestPdfs {
    private TestPdfs() {}

    static byte[] onePage() {
        return save(withPages(1), null);
    }

    static byte[] withoutPages() {
        return save(withPages(0), null);
    }

    static byte[] requiringPassword() {
        return save(withPages(1), new StandardProtectionPolicy("owner", "secreta", new AccessPermission()));
    }

    static byte[] withOwnerPasswordOnly() {
        return save(withPages(1), new StandardProtectionPolicy("owner", "", new AccessPermission()));
    }

    private static PDDocument withPages(int pages) {
        PDDocument document = new PDDocument();
        for (int i = 0; i < pages; i++) document.addPage(new PDPage());
        return document;
    }

    private static byte[] save(PDDocument document, StandardProtectionPolicy protection) {
        try (document; ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            if (protection != null) document.protect(protection);
            document.save(output);
            return output.toByteArray();
        } catch (IOException exception) {
            throw new UncheckedIOException(exception);
        }
    }
}
