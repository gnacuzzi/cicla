package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import org.springframework.stereotype.Component;

/** Extractor de informes con texto seleccionable; no aplica OCR (contrato, sección 9.1). */
@Component
public class PdfLabReportExtractor implements LabReportExtractor {
    @Override
    public ExtractedAnalysis extract(byte[] pdf) {
        // Se completa en los pasos siguientes de SCRUM-39 y SCRUM-41.
        return ExtractedAnalysis.failed();
    }
}
