package ar.edu.itba.cicla.persistence.history;

import ar.edu.itba.cicla.interfaces.history.StudyPageDao;
import ar.edu.itba.cicla.model.history.*;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import java.sql.Date;
import java.time.OffsetDateTime;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class StudyPageJdbcDao implements StudyPageDao {
    private final JdbcTemplate jdbc;
    private final NamedParameterJdbcTemplate named;

    public StudyPageJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
        this.named = new NamedParameterJdbcTemplate(jdbc);
    }

    @Override
    public StudyBounds bounds(long patientId) {
        return jdbc.queryForObject("""
                SELECT (SELECT coalesce(max(id),0) FROM blood_analyses WHERE patient_id = ?) AS analysis_id,
                       (SELECT coalesce(max(id),0) FROM other_studies WHERE patient_id = ?) AS other_id,
                       (SELECT count(*) FROM blood_analyses WHERE patient_id = ? AND status = 'PENDING_REVIEW') AS pending
                """, (rs,row) -> new StudyBounds(rs.getLong("analysis_id"), rs.getLong("other_id"), rs.getLong("pending")),
                patientId, patientId, patientId);
    }

    private String entries(MedicalHistoryQuery query) {
        String dates = query.from() == null ? "" : " AND a.analysis_date BETWEEN :from AND :to";
        String otherDates = query.from() == null ? "" : " AND s.study_date BETWEEN :from AND :to";
        String category = query.categories().isEmpty() ? "" : " AND s.category IN (:categories)";
        return """
                WITH entries AS (
                    SELECT a.id, a.analysis_date AS date, 0 AS kind, a.document_id,
                           NULL::text AS name, NULL::text AS category, NULL::timestamptz AS created_at
                    FROM blood_analyses a
                    WHERE a.patient_id = :patient AND a.status = 'CONFIRMED' AND a.id <= :analysisMax
                      AND :includeBlood
                """ + dates + " UNION ALL " + """
                    SELECT s.id, s.study_date AS date, 1 AS kind, s.document_id, s.name, s.category, s.created_at
                    FROM other_studies s
                    WHERE s.patient_id = :patient AND s.id <= :otherMax
                """ + otherDates + category + ") ";
    }

    private MapSqlParameterSource parameters(long patientId, MedicalHistoryQuery query, StudyBounds bounds) {
        var categories = query.categories().stream().map(c -> c.studyCategory())
                .filter(java.util.Objects::nonNull).map(Enum::name).toList();
        return new MapSqlParameterSource().addValue("patient", patientId)
                .addValue("analysisMax", bounds.analysisId()).addValue("otherMax", bounds.otherStudyId())
                .addValue("includeBlood", query.includes(MedicalHistoryCategory.BLOOD_ANALYSIS))
                .addValue("categories", categories.isEmpty() ? List.of("__NONE__") : categories)
                .addValue("from", query.from() == null ? null : Date.valueOf(query.from()))
                .addValue("to", query.to() == null ? null : Date.valueOf(query.to()));
    }

    @Override
    public long count(long patientId, MedicalHistoryQuery query, StudyBounds bounds) {
        return named.queryForObject(entries(query) + " SELECT count(*) FROM entries",
                parameters(patientId, query, bounds), Long.class);
    }

    @Override
    public List<StudySummary> list(long patientId, MedicalHistoryQuery query, StudyBounds bounds,
                                    StudyPosition after, int limit) {
        var params = parameters(patientId, query, bounds).addValue("limit", limit);
        String continuation = "";
        if (after != null) {
            params.addValue("kind", after.type() == MedicalHistory.Study.Type.BLOOD_ANALYSIS ? 0 : 1).addValue("id", after.id());
            String tie = "(kind > :kind OR (kind = :kind AND id < :id))";
            if (after.date() == null) continuation = " WHERE date IS NULL AND " + tie;
            else {
                params.addValue("date", Date.valueOf(after.date()));
                continuation = " WHERE (date < :date OR date IS NULL OR (date = :date AND " + tie + "))";
            }
        }
        // LIMIT selects parents before joining document metadata/counting results. No relation hydration.
        String sql = entries(query) + ", selected AS (SELECT * FROM entries" + continuation +
                " ORDER BY date DESC NULLS LAST, kind, id DESC LIMIT :limit) " + """
                SELECT s.*, d.original_file_name, d.content_type, d.size_bytes, d.sha256,
                       d.created_at AS document_created_at,
                       CASE WHEN s.kind = 0 THEN
                         (SELECT count(*) FROM blood_analysis_results r WHERE r.analysis_id = s.id)
                         ELSE 0 END AS result_count
                FROM selected s JOIN analysis_documents d ON d.id = s.document_id AND d.patient_id = :patient
                ORDER BY s.date DESC NULLS LAST, s.kind, s.id DESC
                """;
        return named.query(sql, params, (rs,row) -> {
            var document = new AnalysisDocumentMetadata(rs.getLong("document_id"), rs.getString("original_file_name"),
                    rs.getString("content_type"), rs.getLong("size_bytes"), rs.getString("sha256"),
                    rs.getObject("document_created_at", OffsetDateTime.class).toInstant());
            var date = rs.getObject("date", java.time.LocalDate.class);
            boolean blood = rs.getInt("kind") == 0;
            var other = blood ? null : new OtherStudy(rs.getLong("id"), patientId, rs.getString("name"), document,
                    rs.getObject("created_at", OffsetDateTime.class).toInstant(), date,
                    rs.getString("category") == null ? null : StudyCategory.valueOf(rs.getString("category")));
            return new StudySummary(blood ? MedicalHistory.Study.Type.BLOOD_ANALYSIS : MedicalHistory.Study.Type.OTHER_STUDY,
                    rs.getLong("id"), date, document, rs.getLong("result_count"), other);
        });
    }
}
