package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class BiomarkerCatalogJdbcDao implements BiomarkerCatalogDao {
    private static final String BIOMARKER_SELECT = """
            SELECT code, display_name, terminology_system, loinc_code, loinc_version,
                   loinc_name, property, system, scale, method, active
            FROM biomarkers
            """;

    private final JdbcTemplate jdbc;
    private final NamedParameterJdbcTemplate namedJdbc;

    public BiomarkerCatalogJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
        this.namedJdbc = new NamedParameterJdbcTemplate(jdbc);
    }

    @Override
    public List<BiomarkerDefinition> findAllActive() {
        return withDetails(jdbc.query(BIOMARKER_SELECT + " WHERE active ORDER BY display_name, code",
                this::mapBiomarker));
    }

    @Override
    public Optional<BiomarkerDefinition> findByCode(String code) {
        return withDetails(jdbc.query(BIOMARKER_SELECT + " WHERE code = ?", this::mapBiomarker, code))
                .stream().findFirst();
    }

    @Override
    public Map<String, BiomarkerDefinition> findByCodes(Collection<String> codes) {
        Map<String, BiomarkerDefinition> definitions = new LinkedHashMap<>();
        for (var batch : JdbcReadBatches.of(codes)) {
            var selected = namedJdbc.query(BIOMARKER_SELECT + " WHERE code IN (:codes) ORDER BY code",
                    Map.of("codes", batch), this::mapBiomarker);
            for (var definition : withDetails(selected)) definitions.put(definition.code(), definition);
        }
        return definitions;
    }

    @Override
    public List<BiomarkerDefinition> findActiveByNormalizedAlias(String normalizedAlias) {
        return withDetails(jdbc.query(BIOMARKER_SELECT + """
                WHERE active AND code IN (
                    SELECT biomarker_code
                    FROM biomarker_aliases
                    WHERE normalized_alias = ?
                )
                ORDER BY display_name, code
                """, this::mapBiomarker, normalizedAlias));
    }

    @Override
    public Optional<BiomarkerAssociation> findAmbiguousAssociationByNormalizedAlias(String normalizedAlias) {
        return jdbc.query("""
                SELECT reason
                FROM biomarker_ambiguous_aliases
                WHERE normalized_alias = ?
                """, (rs, row) -> BiomarkerAssociation.ambiguous(
                AssociationReason.valueOf(rs.getString("reason")),
                findActiveAmbiguityCandidates(normalizedAlias)), normalizedAlias).stream().findFirst();
    }

    @Override
    public List<String> findIncompatibleContextMarkers() {
        return jdbc.query("""
                SELECT normalized_marker
                FROM biomarker_incompatible_context_markers
                ORDER BY length(normalized_marker) DESC, normalized_marker
                """, (rs, row) -> rs.getString("normalized_marker"));
    }

    @Override
    @Transactional
    public boolean updateResultAssociation(long patientId, long resultId,
                                           BiomarkerAssociation association) {
        int updated = jdbc.update("""
                UPDATE blood_analysis_results r
                SET biomarker_code = ?, association_status = ?, association_reason = ?,
                    updated_at = CURRENT_TIMESTAMP
                FROM blood_analyses a
                WHERE r.analysis_id = a.id AND r.id = ? AND a.patient_id = ?
                """, association.biomarkerCode(), association.status().name(), association.reason().name(),
                resultId, patientId);
        if (updated == 0) return false;

        jdbc.update("DELETE FROM blood_analysis_result_biomarker_candidates WHERE result_id = ?", resultId);
        if (!association.candidateCodes().isEmpty()) {
            jdbc.batchUpdate("""
                    INSERT INTO blood_analysis_result_biomarker_candidates (result_id, biomarker_code)
                    VALUES (?, ?)
                    """, association.candidateCodes(), association.candidateCodes().size(),
                    (statement, code) -> {
                        statement.setLong(1, resultId);
                        statement.setString(2, code);
                    });
        }
        return true;
    }

    @Override
    public Optional<BiomarkerAssociation> findResultAssociation(long patientId, long resultId) {
        return jdbc.query("""
                SELECT r.association_status, r.association_reason, r.biomarker_code
                FROM blood_analysis_results r
                JOIN blood_analyses a ON a.id = r.analysis_id
                WHERE r.id = ? AND a.patient_id = ?
                """, (rs, row) -> new BiomarkerAssociation(
                AssociationStatus.valueOf(rs.getString("association_status")),
                AssociationReason.valueOf(rs.getString("association_reason")),
                rs.getString("biomarker_code"), findCandidateCodes(resultId)), resultId, patientId)
                .stream().findFirst();
    }

    @Override
    @Transactional
    public boolean updateResultBiomarker(long patientId, long resultId, String biomarkerCode) {
        BiomarkerAssociation association = biomarkerCode == null
                ? BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH)
                : BiomarkerAssociation.matched(AssociationReason.NORMALIZED_ALIAS_AND_UNIT, biomarkerCode);
        return updateResultAssociation(patientId, resultId, association);
    }

    @Override
    public Optional<String> findResultBiomarkerCode(long patientId, long resultId) {
        return findResultAssociation(patientId, resultId).map(BiomarkerAssociation::biomarkerCode);
    }

    private List<String> findCandidateCodes(long resultId) {
        return jdbc.query("""
                SELECT biomarker_code
                FROM blood_analysis_result_biomarker_candidates
                WHERE result_id = ?
                ORDER BY biomarker_code
                """, (rs, row) -> rs.getString("biomarker_code"), resultId);
    }

    private List<String> findActiveAmbiguityCandidates(String normalizedAlias) {
        return jdbc.query("""
                SELECT c.biomarker_code
                FROM biomarker_ambiguous_alias_candidates c
                JOIN biomarkers b ON b.code = c.biomarker_code
                WHERE c.normalized_alias = ? AND b.active
                ORDER BY c.biomarker_code
                """, (rs, row) -> rs.getString("biomarker_code"), normalizedAlias);
    }

    private List<BiomarkerDefinition> withDetails(List<BiomarkerDefinition> definitions) {
        Map<String, List<String>> aliases = new HashMap<>();
        Map<String, List<BiomarkerUnit>> units = new HashMap<>();
        for (var batch : JdbcReadBatches.of(definitions.stream().map(BiomarkerDefinition::code).toList())) {
            var parameters = Map.of("codes", batch);
            namedJdbc.query("""
                    SELECT biomarker_code, alias
                    FROM biomarker_aliases
                    WHERE biomarker_code IN (:codes)
                    ORDER BY biomarker_code, normalized_alias
                    """, parameters, (org.springframework.jdbc.core.RowCallbackHandler) rs ->
                    aliases.computeIfAbsent(rs.getString("biomarker_code"), ignored -> new ArrayList<>())
                            .add(rs.getString("alias")));
            namedJdbc.query("""
                    SELECT biomarker_code, unit_alias, normalized_unit, unit_key
                    FROM biomarker_units
                    WHERE biomarker_code IN (:codes)
                    ORDER BY biomarker_code, unit_alias
                    """, parameters, (org.springframework.jdbc.core.RowCallbackHandler) rs ->
                    units.computeIfAbsent(rs.getString("biomarker_code"), ignored -> new ArrayList<>())
                            .add(new BiomarkerUnit(rs.getString("unit_alias"),
                                    rs.getString("normalized_unit"), rs.getString("unit_key"))));
        }
        return definitions.stream().map(d -> new BiomarkerDefinition(d.code(), d.displayName(),
                d.terminologySystem(), d.loincCode(), d.loincVersion(), d.loincName(), d.property(),
                d.system(), d.scale(), d.method(), d.active(),
                aliases.getOrDefault(d.code(), List.of()), units.getOrDefault(d.code(), List.of()))).toList();
    }

    private BiomarkerDefinition mapBiomarker(ResultSet rs, int row) throws SQLException {
        return new BiomarkerDefinition(rs.getString("code"), rs.getString("display_name"),
                rs.getString("terminology_system"), rs.getString("loinc_code"),
                rs.getString("loinc_version"), rs.getString("loinc_name"),
                rs.getString("property"), rs.getString("system"), rs.getString("scale"),
                rs.getString("method"), rs.getBoolean("active"), List.of(), List.of());
    }
}
