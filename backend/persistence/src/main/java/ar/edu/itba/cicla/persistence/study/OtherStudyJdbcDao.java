package ar.edu.itba.cicla.persistence.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import ar.edu.itba.cicla.model.study.NewOtherStudy;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import java.sql.PreparedStatement;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.ArrayList;
import java.util.Collections;
import java.sql.Date;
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
        lockPatient(patientId);
        // Una carga concurrente con la misma clave sigue siendo el mismo envío.
        if (findByIdempotencyKey(patientId, study.idempotencyKey()).isPresent()) {
            throw new DuplicateIdempotencyKeyException();
        }
        String name = availableInitialName(patientId, study.document().fileName());
        long documentId = insertDocument(patientId, study.document());
        var keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("""
                    INSERT INTO other_studies (patient_id, document_id, name, idempotency_key, study_date, category, upload_study_date, upload_category)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (patient_id, idempotency_key) DO NOTHING
                    """, new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setLong(2, documentId);
            statement.setString(3, name);
            statement.setObject(4, study.idempotencyKey());
            statement.setObject(5, study.studyDate());
            statement.setString(6, study.category().name());
            statement.setObject(7, study.studyDate());
            statement.setString(8, study.category().name());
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
    @Transactional
    public boolean deleteById(long patientId, long studyId) {
        lockPatient(patientId);
        // La FK elimina el estudio en cascada junto al documento, en la misma operación.
        return jdbc.update("""
                DELETE FROM analysis_documents d USING other_studies s
                WHERE d.id = s.document_id AND d.patient_id = s.patient_id
                  AND s.id = ? AND s.patient_id = ?
                """, studyId, patientId) == 1;
    }

    @Override
    public List<OtherStudy> findByPatientId(long patientId) {
        return jdbc.query(STUDY_SELECT + " ORDER BY s.study_date DESC NULLS LAST, s.created_at DESC, s.id DESC", this::mapStudy, patientId);
    }

    @Override
    public List<OtherStudy> findForHistory(long patientId, MedicalHistoryQuery query) {
        String sql = STUDY_SELECT;
        var args = new ArrayList<Object>();
        args.add(patientId);
        if (query.from() != null) {
            sql += " AND s.study_date BETWEEN ? AND ?";
            args.add(Date.valueOf(query.from()));
            args.add(Date.valueOf(query.to()));
        }
        if (!query.categories().isEmpty()) {
            var categories = query.categories().stream().map(category -> category.studyCategory())
                    .filter(java.util.Objects::nonNull).map(Enum::name).toList();
            if (categories.isEmpty()) return List.of(); // Only BLOOD_ANALYSIS was selected.
            sql += " AND s.category IN (" + String.join(",", Collections.nCopies(categories.size(), "?")) + ")";
            args.addAll(categories);
        }
        // History breaks ties by ID, independently of the other-studies screen's createdAt order.
        sql += " ORDER BY s.study_date DESC NULLS LAST, s.id DESC";
        return jdbc.query(sql, this::mapStudy, args.toArray());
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

    @Override
    @Transactional
    public Optional<OtherStudy> update(long patientId, long studyId, String name,
                                       LocalDate studyDate, StudyCategory category) {
        lockPatient(patientId);
        if (findById(patientId, studyId).isEmpty()) return Optional.empty();
        if (nameExists(patientId, name, studyId)) throw new DuplicateStudyNameException();
        int updated = jdbc.update("""
                UPDATE other_studies SET name = ?, study_date = ?, category = ?
                WHERE id = ? AND patient_id = ?
                """, name, studyDate, category.name(), studyId, patientId);
        return updated == 0 ? Optional.empty() : findById(patientId, studyId);
    }

    @Override
    public boolean matchesUploadMetadata(long patientId, UUID idempotencyKey,
                                          LocalDate studyDate, StudyCategory category) {
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (SELECT 1 FROM other_studies
                WHERE patient_id = ? AND idempotency_key = ?
                  AND upload_study_date = ? AND upload_category = ?)
                """, Boolean.class, patientId, idempotencyKey, studyDate, category.name()));
    }

    // Serializa las comprobaciones y escrituras de nombres de una misma paciente.
    // Permite conservar los duplicados históricos sin renombrarlos automáticamente.
    private void lockPatient(long patientId) {
        jdbc.queryForList("SELECT id FROM patients WHERE id = ? FOR UPDATE", Long.class, patientId);
    }

    private boolean nameExists(long patientId, String name, long excludedId) {
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (SELECT 1 FROM other_studies
                WHERE patient_id = ? AND id <> ?
                  AND lower(regexp_replace(name, '^[[:space:]]+|[[:space:]]+$', '', 'g'))
                      = lower(regexp_replace(?, '^[[:space:]]+|[[:space:]]+$', '', 'g')))
                """, Boolean.class, patientId, excludedId, name));
    }

    private String availableInitialName(long patientId, String base) {
        String name = base;
        for (int number = 2; nameExists(patientId, name, 0L); number++) {
            String suffix = " (" + number + ")";
            int limit = Math.min(base.length(), 255 - suffix.length());
            if (limit > 0 && Character.isHighSurrogate(base.charAt(limit - 1))) limit--;
            name = base.substring(0, limit) + suffix;
        }
        return name;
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
