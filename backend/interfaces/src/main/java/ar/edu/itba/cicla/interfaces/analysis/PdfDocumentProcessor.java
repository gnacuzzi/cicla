package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;

/** Valida y, para sangre, extrae con presupuesto compartido de tiempo/capacidad. */
public interface PdfDocumentProcessor {
    /**
     * Solo devuelve datos cuando terminó la validación completa del documento.
     * Un fallo anterior/durante esa validación se propaga; no autoriza guardar un borrador.
     * Una extracción ordinaria fallida, posterior a validar, puede devolver FAILED.
     */
    ExtractedAnalysis process(NewAnalysisDocument document, boolean extract);
}
