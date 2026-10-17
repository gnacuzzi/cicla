package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerCatalogDao;
import ar.edu.itba.cicla.model.analysis.BiomarkerDefinition;
import ar.edu.itba.cicla.model.analysis.BiomarkerUnit;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class BiomarkerCatalogJdbcDao implements BiomarkerCatalogDao {
    private static final String BIOMARKER_SELECT = """
            SELECT code, display_name, terminology_system, loinc_code, loinc_version,
                   loinc_name, property, system, scale, method, active
            FROM biomarkers
            """;

    private final JdbcTemplate jdbc;

    public BiomarkerCatalogJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public List<BiomarkerDefinition> findAllActive() {
        return jdbc.query(BIOMARKER_SELECT + " WHERE active ORDER BY display_name, code", this::mapBiomarker);
    }

    @Override
    public Optional<BiomarkerDefinition> findByCode(String code) {
        return jdbc.query(BIOMARKER_SELECT + " WHERE code = ?", this::mapBiomarker, code)
                .stream().findFirst();
    }

    @Override
    public List<BiomarkerDefinition> findActiveByNormalizedAlias(String normalizedAlias) {
        return jdbc.query(BIOMARKER_SELECT + """
                WHERE active AND code IN (
                    SELECT biomarker_code
                    FROM biomarker_aliases
                    WHERE normalized_alias = ?
                )
                ORDER BY display_name, code
                """, this::mapBiomarker, normalizedAlias);
    }

    @Override
    public boolean updateResultBiomarker(long patientId, long resultId, String biomarkerCode) {
        return jdbc.update("""
                UPDATE blood_analysis_results r
                SET biomarker_code = ?, updated_at = CURRENT_TIMESTAMP
                FROM blood_analyses a
                WHERE r.analysis_id = a.id AND r.id = ? AND a.patient_id = ?
                """, biomarkerCode, resultId, patientId) == 1;
    }

    @Override
    public Optional<String> findResultBiomarkerCode(long patientId, long resultId) {
        return jdbc.query("""
                SELECT r.biomarker_code
                FROM blood_analysis_results r
                JOIN blood_analyses a ON a.id = r.analysis_id
                WHERE r.id = ? AND a.patient_id = ? AND r.biomarker_code IS NOT NULL
                """, (rs, row) -> rs.getString("biomarker_code"), resultId, patientId)
                .stream().findFirst();
    }

    private BiomarkerDefinition mapBiomarker(ResultSet rs, int row) throws SQLException {
        String code = rs.getString("code");
        List<String> aliases = jdbc.query("""
                SELECT alias
                FROM biomarker_aliases
                WHERE biomarker_code = ?
                ORDER BY normalized_alias
                """, (aliasResult, aliasRow) -> aliasResult.getString("alias"), code);
        List<BiomarkerUnit> units = jdbc.query("""
                SELECT unit_alias, normalized_unit, unit_key
                FROM biomarker_units
                WHERE biomarker_code = ?
                ORDER BY unit_alias
                """, (unitResult, unitRow) -> new BiomarkerUnit(unitResult.getString("unit_alias"),
                unitResult.getString("normalized_unit"), unitResult.getString("unit_key")), code);
        return new BiomarkerDefinition(code, rs.getString("display_name"),
                rs.getString("terminology_system"), rs.getString("loinc_code"),
                rs.getString("loinc_version"), rs.getString("loinc_name"),
                rs.getString("property"), rs.getString("system"), rs.getString("scale"),
                rs.getString("method"), rs.getBoolean("active"), aliases, units);
    }
}
