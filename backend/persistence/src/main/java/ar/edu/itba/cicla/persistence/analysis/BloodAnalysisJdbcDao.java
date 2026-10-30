package ar.edu.itba.cicla.persistence.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisDao;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.analysis.AnalysisResult;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.AssociationReason;
import ar.edu.itba.cicla.model.analysis.AssociationStatus;
import ar.edu.itba.cicla.model.analysis.BiomarkerAssociation;
import ar.edu.itba.cicla.model.analysis.BiomarkerMeasurement;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.ConfirmedAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.NewBloodAnalysis;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.exception.DuplicateIdempotencyKeyException;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.List;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class BloodAnalysisJdbcDao implements BloodAnalysisDao {
    private static final String ANALYSIS_SELECT = """
            SELECT a.id, a.patient_id, a.status, a.extraction_status, a.analysis_date,
                   a.version, a.created_at, a.updated_at, a.confirmed_at,
                   d.id AS document_id,
                   d.original_file_name AS document_original_file_name,
                   d.content_type AS document_content_type,
                   d.size_bytes AS document_size_bytes,
                   d.sha256 AS document_sha256,
                   d.created_at AS document_created_at
            FROM blood_analyses a
            JOIN analysis_documents d ON d.id = a.document_id
            WHERE a.patient_id = ?
            """;

    private final JdbcTemplate jdbc;
    private final NamedParameterJdbcTemplate namedJdbc;

    public BloodAnalysisJdbcDao(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
        this.namedJdbc = new NamedParameterJdbcTemplate(jdbc);
    }

    @Override
    @Transactional
    public BloodAnalysis createPending(long patientId, NewBloodAnalysis analysis) {
        long documentId = insertDocument(patientId, analysis.document());
        long analysisId = insertAnalysis(patientId, documentId, analysis);
        for (NewAnalysisResult result : analysis.results()) insertResult(analysisId, result);
        for (ExtractionIssue issue : analysis.extractionIssues()) insertIssue(analysisId, issue);
        return findById(patientId, analysisId)
                .orElseThrow(() -> new IllegalStateException("Created analysis could not be loaded"));
    }

    @Override
    @Transactional
    public Optional<BloodAnalysis> updatePending(long patientId, long analysisId,
                                                 long expectedVersion,
                                                 LocalDate analysisDate,
                                                 List<NewAnalysisResult> results,
                                                 List<ExtractionIssue> extractionIssues) {
        int updated = jdbc.update("""
                UPDATE blood_analyses
                SET analysis_date = ?, version = version + 1, updated_at = CURRENT_TIMESTAMP
                WHERE id = ? AND patient_id = ? AND status = 'PENDING_REVIEW' AND version = ?
                """, analysisDate == null ? null : Date.valueOf(analysisDate), analysisId, patientId,
                expectedVersion);
        if (updated == 0) return Optional.empty();

        deleteIssues(analysisId);
        jdbc.update("DELETE FROM blood_analysis_results WHERE analysis_id = ?", analysisId);
        for (NewAnalysisResult result : results) insertResult(analysisId, result);
        for (ExtractionIssue issue : extractionIssues) insertIssue(analysisId, issue);

        return findById(patientId, analysisId);
    }

    @Override
    @Transactional
    public Optional<BloodAnalysis> confirmPending(long patientId, long analysisId,
                                                  long expectedVersion,
                                                  LocalDate analysisDate,
                                                  List<NewAnalysisResult> results) {
        int updated = jdbc.update("""
                UPDATE blood_analyses
                SET analysis_date = ?, status = 'CONFIRMED',
                    confirmed_at = CURRENT_TIMESTAMP, version = version + 1,
                    updated_at = CURRENT_TIMESTAMP
                WHERE id = ? AND patient_id = ? AND status = 'PENDING_REVIEW' AND version = ?
                """, analysisDate == null ? null : Date.valueOf(analysisDate), analysisId, patientId,
                expectedVersion);
        if (updated == 0) return Optional.empty();

        // Las advertencias nunca forman parte del historial confirmado.
        deleteIssues(analysisId);
        jdbc.update("DELETE FROM blood_analysis_results WHERE analysis_id = ?", analysisId);
        for (NewAnalysisResult result : results) insertResult(analysisId, result);

        return findById(patientId, analysisId);
    }

    @Override
    @Transactional
    public Optional<BloodAnalysis> updateConfirmed(long patientId, long analysisId,
                                                   long expectedVersion,
                                                   LocalDate analysisDate,
                                                   List<ConfirmedAnalysisResultUpdate> results) {
        validateConfirmedUpdates(results);
        boolean editable = !jdbc.queryForList("""
                SELECT id
                FROM blood_analyses
                WHERE id = ? AND patient_id = ? AND status = 'CONFIRMED' AND version = ?
                FOR UPDATE
                """, Long.class, analysisId, patientId, expectedVersion).isEmpty();
        if (!editable) return Optional.empty();

        List<Long> storedIds = findResultIds(analysisId);
        Set<Long> retainedIds = results.stream()
                .map(ConfirmedAnalysisResultUpdate::id)
                .filter(Objects::nonNull)
                .collect(Collectors.toSet());
        if (!storedIds.containsAll(retainedIds)) {
            throw new IllegalArgumentException("result id does not belong to analysis");
        }

        for (long storedId : storedIds) {
            if (!retainedIds.contains(storedId)) {
                jdbc.update("DELETE FROM blood_analysis_results WHERE id = ? AND analysis_id = ?",
                        storedId, analysisId);
            }
        }

        moveRetainedResultsToTemporaryPositions(analysisId, results);
        for (ConfirmedAnalysisResultUpdate update : results) {
            if (update.id() == null) insertResult(analysisId, update.result());
            else updateResult(analysisId, update.id(), update.result());
        }

        jdbc.update("""
                UPDATE blood_analyses
                SET analysis_date = ?, version = version + 1, updated_at = CURRENT_TIMESTAMP
                WHERE id = ? AND patient_id = ? AND status = 'CONFIRMED' AND version = ?
                """, Date.valueOf(analysisDate), analysisId, patientId, expectedVersion);
        return findById(patientId, analysisId);
    }

    @Override
    @Transactional
    public boolean deleteById(long patientId, long analysisId) {
        int deleted = jdbc.update("""
                DELETE FROM analysis_documents d
                USING blood_analyses a
                WHERE d.id = a.document_id
                  AND a.id = ?
                  AND a.patient_id = ?
                """, analysisId, patientId);
        return deleted == 1;
    }

    @Override
    public List<BloodAnalysis> findPendingByPatientId(long patientId) {
        String sql = ANALYSIS_SELECT + """
                AND a.status = 'PENDING_REVIEW'
                ORDER BY a.updated_at DESC, a.id DESC
                """;
        return withResults(patientId, jdbc.query(sql, this::mapAnalysis, patientId));
    }

    @Override
    public List<BloodAnalysis> findConfirmedByPatientId(long patientId) {
        return findConfirmedForHistory(patientId, MedicalHistoryQuery.all());
    }

    @Override
    public List<BloodAnalysis> findConfirmedForHistory(long patientId, MedicalHistoryQuery query) {
        String sql = ANALYSIS_SELECT + " AND a.status = 'CONFIRMED'";
        var args = new ArrayList<Object>();
        args.add(patientId);
        // Category selects study cards, never the measurements used by the biomarker summary.
        if (query.from() != null) {
            sql += " AND a.analysis_date BETWEEN ? AND ?";
            args.add(Date.valueOf(query.from()));
            args.add(Date.valueOf(query.to()));
        }
        sql += " ORDER BY a.analysis_date DESC NULLS LAST, a.id DESC";
        return withResults(patientId, jdbc.query(sql, this::mapAnalysis, args.toArray()));
    }

    @Override
    public List<BiomarkerMeasurement> findMeasurementsByBiomarkerCode(long patientId, String biomarkerCode) {
        // Keep the mapper free of per-result reads, including for evolution.
        Map<Long, List<String>> candidates = new HashMap<>();
        jdbc.query("""
                SELECT c.result_id, c.biomarker_code
                FROM blood_analysis_result_biomarker_candidates c
                JOIN blood_analysis_results r ON r.id = c.result_id
                JOIN blood_analyses a ON a.id = r.analysis_id
                WHERE a.patient_id = ? AND a.status = 'CONFIRMED'
                  AND r.association_status = 'MATCHED' AND r.biomarker_code = ?
                ORDER BY c.result_id, c.biomarker_code
                """, (org.springframework.jdbc.core.RowCallbackHandler) rs ->
                candidates.computeIfAbsent(rs.getLong("result_id"), ignored -> new ArrayList<>())
                        .add(rs.getString("biomarker_code")), patientId, biomarkerCode);
        return jdbc.query("""
                SELECT r.id, r.analysis_id, r.position, r.original_name, r.value_text, r.value_type, r.unit,
                       r.reference_minimum, r.reference_minimum_inclusive,
                       r.reference_maximum, r.reference_maximum_inclusive,
                       r.reference_original_text, r.classification,
                       r.classification_reason, r.biomarker_code, r.association_status, r.association_reason,
                       a.analysis_date,
                       d.id AS document_id,
                       d.original_file_name AS document_original_file_name,
                       d.content_type AS document_content_type,
                       d.size_bytes AS document_size_bytes,
                       d.sha256 AS document_sha256,
                       d.created_at AS document_created_at
                FROM blood_analysis_results r
                JOIN blood_analyses a ON a.id = r.analysis_id
                JOIN analysis_documents d ON d.id = a.document_id
                WHERE a.patient_id = ?
                  AND a.status = 'CONFIRMED'
                  AND r.association_status = 'MATCHED'
                  AND r.biomarker_code = ?
                ORDER BY a.analysis_date ASC NULLS LAST, a.id ASC, r.id ASC
                """, (rs, row) -> {
            Date analysisDate = rs.getDate("analysis_date");
            return new BiomarkerMeasurement(analysisDate == null ? null : analysisDate.toLocalDate(),
                    mapResult(rs, candidates.getOrDefault(rs.getLong("id"), List.of())),
                    mapDocument(rs, "document_"));
        }, patientId, biomarkerCode);
    }

    @Override
    public List<BiomarkerMeasurement> findHistoryMeasurements(long patientId, MedicalHistoryQuery query) {
        String sql = """
                SELECT r.id, r.analysis_id, r.position, r.original_name, r.value_text, r.value_type, r.unit,
                       r.reference_minimum, r.reference_minimum_inclusive,
                       r.reference_maximum, r.reference_maximum_inclusive,
                       r.reference_original_text, r.classification,
                       r.classification_reason, r.biomarker_code, r.association_status, r.association_reason,
                       a.analysis_date,
                       d.id AS document_id,
                       d.original_file_name AS document_original_file_name,
                       d.content_type AS document_content_type,
                       d.size_bytes AS document_size_bytes,
                       d.sha256 AS document_sha256,
                       d.created_at AS document_created_at
                FROM blood_analysis_results r
                JOIN blood_analyses a ON a.id = r.analysis_id
                JOIN analysis_documents d ON d.id = a.document_id
                WHERE a.patient_id = ?
                  AND a.status = 'CONFIRMED'
                  AND r.association_status = 'MATCHED'
                """;
        var args = new ArrayList<Object>();
        args.add(patientId);
        if (query.from() != null) {
            sql += " AND a.analysis_date BETWEEN ? AND ?";
            args.add(Date.valueOf(query.from()));
            args.add(Date.valueOf(query.to()));
        }
        sql += " ORDER BY a.analysis_date ASC NULLS LAST, a.id ASC, r.position ASC, r.id ASC";
        return jdbc.query(sql, (rs, row) -> {
            Date analysisDate = rs.getDate("analysis_date");
            return new BiomarkerMeasurement(analysisDate == null ? null : analysisDate.toLocalDate(),
                    mapResult(rs, List.of()),
                    mapDocument(rs, "document_"));
        }, args.toArray());
    }

    @Override
    public Optional<BloodAnalysis> findById(long patientId, long analysisId) {
        return findOne(ANALYSIS_SELECT + " AND a.id = ?", patientId, analysisId);
    }

    @Override
    public Optional<BloodAnalysis> findByIdempotencyKey(long patientId, UUID idempotencyKey) {
        return findOne(ANALYSIS_SELECT + " AND a.idempotency_key = ?", patientId, idempotencyKey);
    }

    private Optional<BloodAnalysis> findOne(String sql, Object... args) {
        return jdbc.query(sql, this::mapAnalysis, args).stream()
                .findFirst()
                .map(analysis -> withResults(analysis.patientId(), List.of(analysis)).getFirst());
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
            statement.setLong(4, document.sizeBytes());
            statement.setString(5, document.sha256());
            statement.setBytes(6, document.content());
            return statement;
        }, keyHolder);
        return generatedId(keyHolder, "Document");
    }

    private long insertAnalysis(long patientId, long documentId, NewBloodAnalysis analysis) {
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbc.update(connection -> {
            PreparedStatement statement = connection.prepareStatement("""
                    INSERT INTO blood_analyses
                        (patient_id, document_id, idempotency_key, status, extraction_status, analysis_date)
                    VALUES (?, ?, ?, 'PENDING_REVIEW', ?, ?)
                    ON CONFLICT (patient_id, idempotency_key) DO NOTHING
                    """, new String[]{"id"});
            statement.setLong(1, patientId);
            statement.setLong(2, documentId);
            statement.setObject(3, analysis.idempotencyKey());
            statement.setString(4, analysis.extractionStatus().name());
            if (analysis.analysisDate() == null) statement.setNull(5, Types.DATE);
            else statement.setDate(5, Date.valueOf(analysis.analysisDate()));
            return statement;
        }, keyHolder);
        // La excepción revierte la transacción, incluido el documento ya insertado.
        if (keyHolder.getKey() == null) throw new DuplicateIdempotencyKeyException();
        return generatedId(keyHolder, "Analysis");
    }

    private void insertResult(long analysisId, NewAnalysisResult result) {
        ReferenceRange range = result.referenceRange();
        jdbc.update("""
                        INSERT INTO blood_analysis_results
                            (analysis_id, position, original_name, value_text, value_type, unit,
                             reference_minimum, reference_minimum_inclusive,
                             reference_maximum, reference_maximum_inclusive,
                             reference_original_text, classification, classification_reason)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                analysisId, result.position(), result.originalName(), result.value(), result.valueType().name(),
                result.unit(), range == null ? null : range.minimum(),
                range == null ? null : range.minimumInclusive(), range == null ? null : range.maximum(),
                range == null ? null : range.maximumInclusive(), range == null ? null : range.originalText(),
                result.classification().name(), result.classificationReason().name());
    }

    private void updateResult(long analysisId, long resultId, NewAnalysisResult result) {
        ReferenceRange range = result.referenceRange();
        jdbc.update("DELETE FROM blood_analysis_result_biomarker_candidates WHERE result_id = ?", resultId);
        int updated = jdbc.update("""
                        UPDATE blood_analysis_results
                        SET position = ?, original_name = ?, value_text = ?, value_type = ?, unit = ?,
                            reference_minimum = ?, reference_minimum_inclusive = ?,
                            reference_maximum = ?, reference_maximum_inclusive = ?, reference_original_text = ?,
                            classification = ?, classification_reason = ?, biomarker_code = NULL,
                            association_status = 'UNMATCHED', association_reason = 'NO_CATALOG_MATCH',
                            updated_at = CURRENT_TIMESTAMP
                        WHERE id = ? AND analysis_id = ?
                        """,
                result.position(), result.originalName(), result.value(), result.valueType().name(), result.unit(),
                range == null ? null : range.minimum(), range == null ? null : range.minimumInclusive(),
                range == null ? null : range.maximum(), range == null ? null : range.maximumInclusive(),
                range == null ? null : range.originalText(), result.classification().name(),
                result.classificationReason().name(), resultId, analysisId);
        if (updated != 1) throw new IllegalStateException("Analysis result is no longer available");
    }

    private List<Long> findResultIds(long analysisId) {
        return jdbc.queryForList("""
                SELECT id
                FROM blood_analysis_results
                WHERE analysis_id = ?
                ORDER BY id
                """, Long.class, analysisId);
    }

    private void moveRetainedResultsToTemporaryPositions(long analysisId,
                                                         List<ConfirmedAnalysisResultUpdate> results) {
        List<Long> retainedIds = results.stream()
                .map(ConfirmedAnalysisResultUpdate::id)
                .filter(Objects::nonNull)
                .toList();
        if (retainedIds.isEmpty()) return;

        Integer storedMaximum = jdbc.queryForObject("""
                SELECT COALESCE(MAX(position), -1)
                FROM blood_analysis_results
                WHERE analysis_id = ?
                """, Integer.class, analysisId);
        int requestedMaximum = results.stream()
                .mapToInt(update -> update.result().position())
                .max()
                .orElse(-1);
        int temporaryPosition = Math.addExact(Math.max(storedMaximum, requestedMaximum), 1);
        for (long resultId : retainedIds) {
            jdbc.update("""
                    UPDATE blood_analysis_results
                    SET position = ?
                    WHERE id = ? AND analysis_id = ?
                    """, temporaryPosition++, resultId, analysisId);
        }
    }

    private static void validateConfirmedUpdates(List<ConfirmedAnalysisResultUpdate> results) {
        if (results == null) throw new IllegalArgumentException("results are required");
        Set<Long> ids = new HashSet<>();
        Set<Integer> positions = new HashSet<>();
        boolean valid = results.stream().allMatch(update -> update != null
                && (update.id() == null || ids.add(update.id()))
                && positions.add(update.result().position()));
        if (!valid) throw new IllegalArgumentException("result ids and positions must be unique");
    }

    private void insertIssue(long analysisId, ExtractionIssue issue) {
        jdbc.update("""
                        INSERT INTO blood_analysis_extraction_issues (analysis_id, result_position, code)
                        VALUES (?, ?, ?)
                        """,
                analysisId, issue.resultPosition(), issue.code().name());
    }

    private void deleteIssues(long analysisId) {
        jdbc.update("DELETE FROM blood_analysis_extraction_issues WHERE analysis_id = ?", analysisId);
    }

    private List<BloodAnalysis> withResults(long patientId, List<BloodAnalysis> analyses) {
        Map<Long, List<AnalysisResult>> results = new HashMap<>();
        Map<Long, List<ExtractionIssue>> issues = new HashMap<>();
        for (var batch : JdbcReadBatches.of(analyses.stream().map(BloodAnalysis::id).toList())) {
            var parameters = Map.of("patientId", patientId, "analysisIds", batch);
            // Separate queries avoid multiplying results x candidates x warnings in a single JOIN.
            Map<Long, List<String>> candidates = new HashMap<>();
            namedJdbc.query("""
                    SELECT c.result_id, c.biomarker_code
                    FROM blood_analysis_result_biomarker_candidates c
                    JOIN blood_analysis_results r ON r.id = c.result_id
                    JOIN blood_analyses a ON a.id = r.analysis_id
                    WHERE a.patient_id = :patientId AND a.id IN (:analysisIds)
                    ORDER BY c.result_id, c.biomarker_code
                    """, parameters, (org.springframework.jdbc.core.RowCallbackHandler) rs ->
                    candidates.computeIfAbsent(rs.getLong("result_id"), ignored -> new ArrayList<>())
                            .add(rs.getString("biomarker_code")));
            namedJdbc.query("""
                    SELECT r.id, r.analysis_id, r.position, r.original_name, r.value_text, r.value_type, r.unit,
                           r.reference_minimum, r.reference_minimum_inclusive,
                           r.reference_maximum, r.reference_maximum_inclusive,
                           r.reference_original_text, r.classification, r.classification_reason,
                           r.biomarker_code, r.association_status, r.association_reason
                    FROM blood_analysis_results r
                    JOIN blood_analyses a ON a.id = r.analysis_id
                    WHERE a.patient_id = :patientId AND a.id IN (:analysisIds)
                    ORDER BY r.analysis_id, r.position, r.id
                    """, parameters, (org.springframework.jdbc.core.RowCallbackHandler) rs ->
                    results.computeIfAbsent(rs.getLong("analysis_id"), ignored -> new ArrayList<>())
                            .add(mapResult(rs, candidates.getOrDefault(rs.getLong("id"), List.of()))));
            namedJdbc.query("""
                    SELECT i.analysis_id, i.result_position, i.code
                    FROM blood_analysis_extraction_issues i
                    JOIN blood_analyses a ON a.id = i.analysis_id
                    WHERE a.patient_id = :patientId AND a.id IN (:analysisIds)
                    ORDER BY i.analysis_id, i.id
                    """, parameters, (org.springframework.jdbc.core.RowCallbackHandler) rs ->
                    issues.computeIfAbsent(rs.getLong("analysis_id"), ignored -> new ArrayList<>())
                            .add(new ExtractionIssue(rs.getObject("result_position", Integer.class),
                                    ExtractionIssueCode.valueOf(rs.getString("code")))));
        }
        return analyses.stream().map(analysis -> new BloodAnalysis(analysis.id(), analysis.patientId(),
                analysis.document(), analysis.status(), analysis.extractionStatus(), analysis.analysisDate(),
                results.getOrDefault(analysis.id(), List.of()), issues.getOrDefault(analysis.id(), List.of()),
                analysis.version(), analysis.createdAt(), analysis.updatedAt(), analysis.confirmedAt())).toList();
    }

    private BloodAnalysis mapAnalysis(ResultSet rs, int row) throws SQLException {
        Date analysisDate = rs.getDate("analysis_date");
        OffsetDateTime confirmedAt = rs.getObject("confirmed_at", OffsetDateTime.class);
        return new BloodAnalysis(rs.getLong("id"), rs.getLong("patient_id"),
                mapDocument(rs, "document_"), AnalysisStatus.valueOf(rs.getString("status")),
                ExtractionStatus.valueOf(rs.getString("extraction_status")),
                analysisDate == null ? null : analysisDate.toLocalDate(), List.of(), List.of(),
                rs.getLong("version"), instant(rs, "created_at"), instant(rs, "updated_at"),
                confirmedAt == null ? null : confirmedAt.toInstant());
    }

    private AnalysisResult mapResult(ResultSet rs, List<String> candidateCodes) throws SQLException {
        String minimum = rs.getString("reference_minimum");
        String maximum = rs.getString("reference_maximum");
        String originalText = rs.getString("reference_original_text");
        ReferenceRange range = minimum == null && maximum == null && originalText == null
                ? null : new ReferenceRange(minimum, maximum, originalText,
                rs.getObject("reference_minimum_inclusive", Boolean.class),
                rs.getObject("reference_maximum_inclusive", Boolean.class));
        return new AnalysisResult(rs.getLong("id"), rs.getLong("analysis_id"), rs.getInt("position"),
                rs.getString("original_name"), rs.getString("value_text"),
                AnalysisValueType.valueOf(rs.getString("value_type")), rs.getString("unit"), range,
                ResultClassification.valueOf(rs.getString("classification")),
                ClassificationReason.valueOf(rs.getString("classification_reason")),
                new BiomarkerAssociation(AssociationStatus.valueOf(rs.getString("association_status")),
                        AssociationReason.valueOf(rs.getString("association_reason")),
                        rs.getString("biomarker_code"), candidateCodes));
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
}
