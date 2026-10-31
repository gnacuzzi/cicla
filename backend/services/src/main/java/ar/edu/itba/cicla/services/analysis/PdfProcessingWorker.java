package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.io.PrintStream;

/** JVM descartable, sin Spring, credenciales, acceso a base ni persistencia. */
public final class PdfProcessingWorker {
    public static void main(String[] args) throws IOException {
        var output = new DataOutputStream(new BufferedOutputStream(System.out));
        // PDFBox/logging nunca comparte el pipe binario ni emite contenido del informe.
        System.setOut(new PrintStream(OutputStream.nullOutputStream()));
        try (output; var input = new DataInputStream(new BufferedInputStream(System.in))) {
            try {
                var request = PdfWorkerProtocol.readRequest(input);
                var extractor = new PdfLabReportExtractor(request.clock(), request.limits());
                var result = process(request, extractor);
                output.writeByte(0);
                PdfWorkerProtocol.writeResult(output, result);
            } catch (InvalidAnalysisDocumentException rejection) {
                output.writeByte(1);
                output.writeUTF(rejection.reason().name());
                output.writeUTF(rejection.getMessage());
            }
            output.flush();
        }
    }

    static ExtractedAnalysis process(PdfWorkerProtocol.Request request, LabReportExtractor extractor) {
        PdfDocumentValidator.validate(request.document(), request.limits());
        if (!request.extract()) return ExtractedAnalysis.failed();
        try {
            return extractor.extract(request.document().content());
        } catch (InvalidAnalysisDocumentException rejection) {
            throw rejection;
        } catch (RuntimeException ordinaryExtractionFailure) {
            return ExtractedAnalysis.failed();
        }
    }
}
