package ar.edu.itba.cicla.interfaces.analysis;

import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;

public interface BiomarkerCatalogDao {
    /**
     * Devuelve las definiciones habilitadas para realizar asociaciones automáticas, ordenadas de
     * forma estable por nombre visible y código.
     */
    List<BiomarkerDefinition> findAllActive();

    /**
     * Busca una definición por su código interno de Cicla. También permite recuperar una
     * definición inactiva para poder interpretar asociaciones históricas.
     */
    Optional<BiomarkerDefinition> findByCode(String code);

    /**
     * Recupera definiciones completas por códigos, incluidas las inactivas, indexadas por código.
     * Omite códigos inexistentes y tolera repetidos. Una colección vacía no consulta persistencia.
     * La implementación JDBC acota los lotes sin realizar consultas por cada definición.
     */
    Map<String, BiomarkerDefinition> findByCodes(Collection<String> codes);

    /**
     * Devuelve los biomarcadores activos que tienen exactamente el alias normalizado recibido.
     * El llamador debe normalizar el nombre original antes de invocar este método. Una lista vacía
     * significa que el catálogo no contiene candidatos; más de uno representa una posible
     * ambigüedad que debe resolver la capa de servicio.
     */
    List<BiomarkerDefinition> findActiveByNormalizedAlias(String normalizedAlias);

    /**
     * Recupera una regla de ambigüedad configurada para un alias que deliberadamente no debe
     * producir una asociación automática, aunque apunte a uno o más candidatos conocidos.
     */
    Optional<BiomarkerAssociation> findAmbiguousAssociationByNormalizedAlias(String normalizedAlias);

    /**
     * Devuelve expresiones normalizadas que declaran un contexto incompatible con este catálogo
     * de análisis de sangre, ordenadas desde la más específica hasta la más corta.
     */
    List<String> findIncompatibleContextMarkers();

    /**
     * Reemplaza de forma atómica la decisión de asociación de un resultado y sus candidatos.
     * Devuelve {@code false} si el resultado no existe o no pertenece a la paciente.
     */
    boolean updateResultAssociation(long patientId, long resultId, BiomarkerAssociation association);

    /**
     * Recupera la decisión persistida para un resultado de la paciente. Devuelve vacío si el
     * resultado no existe o pertenece a otra paciente.
     */
    Optional<BiomarkerAssociation> findResultAssociation(long patientId, long resultId);

    /**
     * Asocia un resultado con un biomarcador del catálogo o elimina la asociación al recibir
     * {@code null}. Devuelve {@code false} si el resultado no existe o no pertenece a la paciente.
     * Un código no nulo debe corresponder a una definición existente.
     */
    boolean updateResultBiomarker(long patientId, long resultId, String biomarkerCode);

    /**
     * Recupera el código asignado a un resultado de la paciente. Devuelve vacío si no hay una
     * asociación o si el resultado no existe o pertenece a otra paciente.
     */
    Optional<String> findResultBiomarkerCode(long patientId, long resultId);
}
