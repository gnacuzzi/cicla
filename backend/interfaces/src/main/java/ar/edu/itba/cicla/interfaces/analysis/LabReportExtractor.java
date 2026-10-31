package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;

/** Obtiene los resultados de un informe de laboratorio como asistencia al registro. */
public interface LabReportExtractor {
    /**
     * Extrae lo que pueda reconocer de un PDF ya validado. Si no reconoce resultados devuelve
     * {@link ExtractedAnalysis#failed()}. Los rechazos documentales se propagan. El flujo HTTP usa
     * PdfDocumentProcessor para aislar este algoritmo y acotar sus recursos.
     */
    ExtractedAnalysis extract(byte[] pdf);
}
