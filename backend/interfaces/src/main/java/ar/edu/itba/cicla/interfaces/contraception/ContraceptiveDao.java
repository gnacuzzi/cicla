package ar.edu.itba.cicla.interfaces.contraception;

import ar.edu.itba.cicla.model.contraception.ContraceptiveMethod;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import java.util.List;
import java.util.Optional;

public interface ContraceptiveDao {
    List<ContraceptiveMethod> findAllActiveMethods();

    /** Incluye métodos inactivos para poder interpretar el historial. */
    Optional<ContraceptiveMethod> findMethodByCode(String code);

    Optional<ContraceptiveSelection> findCurrent(long patientId);

    /** Incluye la selección actual y las anteriores, de más reciente a más antigua. */
    List<ContraceptiveSelection> findHistory(long patientId);

    /**
     * Reemplaza la selección actual de forma atómica, conservando las anteriores.
     * El nombre debe llegar normalizado por el servicio; las fechas son de registro,
     * no de inicio o fin clínico del método. Una selección idéntica conserva su ID y fecha.
     * Devuelve vacío si no existe la paciente o el método no está disponible.
     */
    Optional<ContraceptiveSelection> replaceCurrent(long patientId, String methodCode, String methodName);
}
