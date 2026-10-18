package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

/** Resultado recalculado que reemplaza una fila de un análisis confirmado o agrega una nueva. */
public record ConfirmedAnalysisResultUpdate(Long id, NewAnalysisResult result) {
    public ConfirmedAnalysisResultUpdate {
        if (id != null && id <= 0) throw new IllegalArgumentException("id must be positive");
        Objects.requireNonNull(result, "result");
    }
}
