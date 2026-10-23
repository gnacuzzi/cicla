package ar.edu.itba.cicla.interfaces.contraception;

import ar.edu.itba.cicla.model.contraception.ContraceptiveMethod;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import java.util.List;
import java.util.Optional;

public interface ContraceptiveService {
    List<ContraceptiveMethod> methods();
    Optional<ContraceptiveSelection> current(long patientId);
    List<ContraceptiveSelection> history(long patientId);

    /**
     * Valida y normaliza una selección antes de reemplazar el registro actual.
     * Devuelve vacío si la paciente ya no existe o el método dejó de estar
     * disponible antes de que el DAO pudiera guardar el cambio.
     */
    Optional<ContraceptiveSelection> select(long patientId, String methodCode, String methodName);
}
