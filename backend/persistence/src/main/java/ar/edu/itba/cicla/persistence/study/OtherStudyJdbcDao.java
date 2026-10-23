package ar.edu.itba.cicla.persistence.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import java.sql.PreparedStatement;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class OtherStudyJdbcDao implements OtherStudyDao {
    private static final String STUDY_SELECT = """
            SELECT s.id, s.patient_id, s.name, s.created_at, s.study_date, s.category,
                   d.id AS document_id, d.original_file_name, d.content_type,
                   d.size_bytes, d.sha256, d.created_at AS document_created_at
            FROM other_studies s
            JOIN analysis_documents d ON d.id = s.document_id AND d.patient_id = s.patient_id
            WHERE s.patient_id = ?
            """;

    private final JdbcTemplate jdbc;

    public OtherStudyJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    @Transactional
    public OtherStudy create(long patientId, NewOtherStudy study) {
        long documentId = insertDocument(patientId, study.document());
        var keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("""
                    INSERT INTO other_studies (patient_id, document_id, name, idempotency_key, study_date, category)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT (patient_id, idempotency_key) DO NOTHING
                    """, new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setLong(2, documentId);
            statement.setString(3, study.document().fileName());
            statement.setObject(4, study.idempotencyKey());
            statement.setObject(5, study.studyDate());
            statement.setString(6, study.category().name());
            return statement;
        }, keyHolder);
        // La excepción revierte también la inserción del documento original.
        Number key = keyHolder.getKey();
        if (key == null) throw new DuplicateIdempotencyKeyException();
        return findById(patientId, key.longValue())
                .orElseThrow(() -> new IllegalStateException("Created study could not be loaded"));
    }

    private long insertDocument(long patientId, NewAnalysisDocument document) {
        var keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("""
                    INSERT INTO analysis_documents
                        (patient_id, original_file_name, content_type, size_bytes, sha256, content)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setString(2, document.fileName());
            statement.setString(3, document.contentType());
            statement.setLong(4, document.sizeBytes());
            statement.setString(5, document.sha256());
            statement.setBytes(6, document.content());
            return statement;
        }, keyHolder);
        Number key = keyHolder.getKey();
        if (key == null) throw new IllegalStateException("Document id was not generated");
        return key.longValue();
    }

    @Override
    public Optional<OtherStudy> findById(long patientId, long studyId) {
        return findOne(STUDY_SELECT + " AND s.id = ?", patientId, studyId);
    }

    @Override
    public Optional<OtherStudy> findByIdempotencyKey(long patientId, UUID idempotencyKey) {
        return findOne(STUDY_SELECT + " AND s.idempotency_key = ?", patientId, idempotencyKey);
    }

    @Override
    public List<OtherStudy> findByPatientId(long patientId) {
        return jdbc.query(STUDY_SELECT + " ORDER BY s.study_date DESC NULLS LAST, s.created_at DESC, s.id DESC", this::mapStudy, patientId);
    }

    @Override
    public Optional<AnalysisDocument> findDocumentByStudyId(long patientId, long studyId) {
        return jdbc.query("""
                SELECT d.* FROM analysis_documents d
                JOIN other_studies s ON s.document_id = d.id AND s.patient_id = d.patient_id
                WHERE s.patient_id = ? AND s.id = ?
                """, (rs, row) -> new AnalysisDocument(new AnalysisDocumentMetadata(rs.getLong("id"),
                rs.getString("original_file_name"), rs.getString("content_type"), rs.getLong("size_bytes"),
                rs.getString("sha256"), rs.getObject("created_at", OffsetDateTime.class).toInstant()),
                rs.getBytes("content")), patientId, studyId).stream().findFirst();
    }

    private Optional<OtherStudy> findOne(String sql, Object... args) {
        return jdbc.query(sql, this::mapStudy, args).stream().findFirst();
    }

    private OtherStudy mapStudy(java.sql.ResultSet rs, int row) throws java.sql.SQLException {
        return new OtherStudy(
                rs.getLong("id"), rs.getLong("patient_id"), rs.getString("name"),
                new AnalysisDocumentMetadata(rs.getLong("document_id"), rs.getString("original_file_name"),
                        rs.getString("content_type"), rs.getLong("size_bytes"), rs.getString("sha256"),
                        rs.getObject("document_created_at", OffsetDateTime.class).toInstant()),
                rs.getObject("created_at", OffsetDateTime.class).toInstant(),
                rs.getObject("study_date", LocalDate.class),
                rs.getString("category") == null ? null : StudyCategory.valueOf(rs.getString("category")));
    }
}
