package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.BiomarkerEvolution;
import java.util.Optional;

public interface BiomarkerService {
    /**
     * Recupera la evolución del biomarcador activo para la paciente. Una evolución puede no tener
     * mediciones; se devuelve vacío únicamente cuando el código no pertenece al catálogo activo.
     */
    Optional<BiomarkerEvolution> findEvolution(long patientId, String biomarkerCode,
            ar.edu.itba.cicla.model.history.MedicalHistoryQuery query);
    Optional<BiomarkerEvolution> findEvolution(long patientId, String biomarkerCode);
}
