package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.HexFormat;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class BloodAnalysisJdbcDao implements BloodAnalysisDao {
    private static final String ANALYSIS_SELECT = """
            SELECT a.id, a.patient_id, a.status, a.extraction_status, a.analysis_date,
                   a.created_at, a.updated_at, a.confirmed_at,
                   d.id AS document_id,
                   d.original_file_name AS document_original_file_name,
                   d.content_type AS document_content_type,
                   d.size_bytes AS document_size_bytes,
                   d.sha256 AS document_sha256,
                   d.created_at AS document_created_at
            FROM blood_analyses a
            JOIN analysis_documents d ON d.id = a.document_id
            WHERE a.patient_id = ? AND a.id = ?
            """;

    private final JdbcTemplate jdbc;

    public BloodAnalysisJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    @Transactional
    public BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis) {
        long documentId = insertDocument(patientId, analysis.document());
        long analysisId = insertAnalysis(patientId, documentId, analysis);
        for (NewAnalysisResult result : analysis.results()) insertResult(analysisId, result);
        return findById(patientId, analysisId)
                .orElseThrow(() -> new IllegalStateException("Created analysis could not be loaded"));
    }

    @Override
    @Transactional
    public Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                                 LocalDate analysisDate,
                                                 List<NewAnalysisResult> results) {
        int updated = jdbc.update("""
                UPDATE blood_analyses
                SET analysis_date = ?, updated_at = CURRENT_TIMESTAMP
                WHERE id = ? AND patient_id = ? AND status = 'PENDING_REVIEW'
                """, analysisDate == null ? null : Date.valueOf(analysisDate), analysisId, patientId);
        if (updated == 0) return Optional.empty();

        jdbc.update("DELETE FROM blood_analysis_results WHERE analysis_id = ?", analysisId);
        for (NewAnalysisResult result : results) insertResult(analysisId, result);

        return findById(patientId, analysisId);
    }

    @Override
    public Optional<BloodAnalysis> findById(long patientId, long analysisId) {
        return jdbc.query(ANALYSIS_SELECT, this::mapAnalysis, patientId, analysisId).stream()
                .findFirst()
                .map(analysis -> new BloodAnalysis(analysis.id(), analysis.patientId(), analysis.document(),
                        analysis.status(), analysis.extractionStatus(), analysis.analysisDate(),
                        findResults(analysis.id()), analysis.createdAt(), analysis.updatedAt(), analysis.confirmedAt()));
    }

    @Override
    public Optional<AnalysisDocument> findDocumentByAnalysisId(long patientId, long analysisId) {
        String sql = """
                SELECT d.id, d.original_file_name, d.content_type, d.size_bytes,
                       d.sha256, d.created_at, d.content
                FROM blood_analyses a
                JOIN analysis_documents d ON d.id = a.document_id
                WHERE a.patient_id = ? AND a.id = ?
                """;
        return jdbc.query(sql, (rs, row) -> new AnalysisDocument(mapDocument(rs, ""), rs.getBytes("content")),
                patientId, analysisId).stream().findFirst();
    }

    private long insertDocument(long patientId, NewAnalysisDocument document) {
        byte[] content = document.content();
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("""
                    INSERT INTO analysis_documents
                        (patient_id, original_file_name, content_type, size_bytes, sha256, content)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setString(2, document.fileName());
            statement.setString(3, document.contentType());
            statement.setLong(4, content.length);
            statement.setString(5, sha256(content));
            statement.setBytes(6, content);
            return statement;
        }, keyHolder);
        return generatedId(keyHolder, "Document");
    }

    private long insertAnalysis(long patientId, long documentId, NewBloodAnalysis analysis) {
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("""
                    INSERT INTO blood_analyses
                        (patient_id, document_id, status, extraction_status, analysis_date)
                    VALUES (?, ?, 'PENDING_REVIEW', ?, ?)
                    """, new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setLong(2, documentId);
            statement.setString(3, analysis.extractionStatus().name());
            if (analysis.analysisDate() == null) statement.setNull(4, Types.DATE);
            else statement.setDate(4, Date.valueOf(analysis.analysisDate()));
            return statement;
        }, keyHolder);
        return generatedId(keyHolder, "Analysis");
    }

    private void insertResult(long analysisId, NewAnalysisResult result) {
        ReferenceRange range = result.referenceRange();
        jdbc.update("""
                        INSERT INTO blood_analysis_results
                            (analysis_id, position, original_name, value_text, value_type, unit,
                             reference_minimum, reference_maximum, reference_original_text, classification)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                analysisId, result.position(), result.originalName(), result.value(), result.valueType().name(),
                result.unit(), range == null ? null : range.minimum(), range == null ? null : range.maximum(),
                range == null ? null : range.originalText(), result.classification().name());
    }

    private List<AnalysisResult> findResults(long analysisId) {
        return jdbc.query("""
                SELECT id, analysis_id, position, original_name, value_text, value_type, unit,
                       reference_minimum, reference_maximum, reference_original_text, classification
                FROM blood_analysis_results
                WHERE analysis_id = ?
                ORDER BY position, id
                """, this::mapResult, analysisId);
    }

    private BloodAnalysis mapAnalysis(ResultSet rs, int row) throws SQLException {
        Date analysisDate = rs.getDate("analysis_date");
        OffsetDateTime confirmedAt = rs.getObject("confirmed_at", OffsetDateTime.class);
        return new BloodAnalysis(rs.getLong("id"), rs.getLong("patient_id"),
                mapDocument(rs, "document_"), AnalysisStatus.valueOf(rs.getString("status")),
                ExtractionStatus.valueOf(rs.getString("extraction_status")),
                analysisDate == null ? null : analysisDate.toLocalDate(), List.of(),
                instant(rs, "created_at"), instant(rs, "updated_at"),
                confirmedAt == null ? null : confirmedAt.toInstant());
    }

    private AnalysisResult mapResult(ResultSet rs, int row) throws SQLException {
        String minimum = rs.getString("reference_minimum");
        String maximum = rs.getString("reference_maximum");
        String originalText = rs.getString("reference_original_text");
        ReferenceRange range = minimum == null && maximum == null && originalText == null
                ? null : new ReferenceRange(minimum, maximum, originalText);
        return new AnalysisResult(rs.getLong("id"), rs.getLong("analysis_id"), rs.getInt("position"),
                rs.getString("original_name"), rs.getString("value_text"),
                AnalysisValueType.valueOf(rs.getString("value_type")), rs.getString("unit"), range,
                ResultClassification.valueOf(rs.getString("classification")));
    }

    private AnalysisDocumentMetadata mapDocument(ResultSet rs, String prefix) throws SQLException {
        return new AnalysisDocumentMetadata(rs.getLong(prefix + "id"),
                rs.getString(prefix + "original_file_name"), rs.getString(prefix + "content_type"),
                rs.getLong(prefix + "size_bytes"), rs.getString(prefix + "sha256"),
                instant(rs, prefix + "created_at"));
    }

    private static Instant instant(ResultSet rs, String column) throws SQLException {
        return rs.getObject(column, OffsetDateTime.class).toInstant();
    }

    private static long generatedId(KeyHolder keyHolder, String resource) {
        Number key = keyHolder.getKey();
        if (key == null) throw new IllegalStateException(resource + " id was not generated");
        return key.longValue();
    }

    private static String sha256(byte[] content) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(content));
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException("SHA-256 is not available", exception);
        }
    }
}
