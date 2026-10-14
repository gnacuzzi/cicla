package ar.edu.itba.cicla.model.analysis;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Datos que la extracción automática obtuvo de un informe, todavía sin revisar por la paciente.
 * {@code analysisDate} es {@code null} si no se pudo identificar.
 */
public record ExtractedAnalysis(LocalDate analysisDate, ExtractionStatus status, List<NewAnalysisResult> results,
                                List<ExtractionIssue> issues) {
    public ExtractedAnalysis {
        Objects.requireNonNull(status, "status");
        results = List.copyOf(Objects.requireNonNull(results, "results"));
        issues = List.copyOf(Objects.requireNonNull(issues, "issues"));
        if (status == ExtractionStatus.FAILED && !results.isEmpty()) {
            throw new IllegalArgumentException("a failed extraction has no results");
        }
        Set<Integer> positions = results.stream().map(NewAnalysisResult::position).collect(Collectors.toSet());
        boolean known = issues.stream()
                .allMatch(issue -> issue.resultPosition() == null || positions.contains(issue.resultPosition()));
        if (!known) throw new IllegalArgumentException("issues must refer to extracted results");
    }

    public static ExtractedAnalysis failed() {
        return new ExtractedAnalysis(null, ExtractionStatus.FAILED, List.of(), List.of());
    }

    /**
     * Advertencias y estado según el contrato (secciones 3.4 y 9.2): un resultado numérico sin unidad o
     * sin rango y un análisis sin fecha, o con una fecha que hay que revisar, generan una advertencia, y
     * solo una extracción sin advertencias queda {@code COMPLETED}.
     *
     * @param dateNeedsReview si la fecha se eligió entre varias candidatas o por descarte.
     */
    public static ExtractedAnalysis of(LocalDate analysisDate, boolean dateNeedsReview,
                                       List<NewAnalysisResult> results) {
        if (results.isEmpty()) return failed();
        List<ExtractionIssue> issues = new ArrayList<>();
        if (analysisDate == null) issues.add(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_NOT_EXTRACTED));
        else if (dateNeedsReview) issues.add(ExtractionIssue.forAnalysis(ExtractionIssueCode.DATE_REVIEW_REQUIRED));
        for (NewAnalysisResult result : results) {
            if (!isNumeric(result.valueType())) continue;
            if (result.unit() == null) {
                issues.add(ExtractionIssue.forResult(result.position(), ExtractionIssueCode.UNIT_NOT_EXTRACTED));
            }
            if (result.referenceRange() == null) {
                issues.add(ExtractionIssue.forResult(result.position(), ExtractionIssueCode.RANGE_NOT_EXTRACTED));
            }
        }
        ExtractionStatus status = issues.isEmpty() ? ExtractionStatus.COMPLETED : ExtractionStatus.PARTIAL;
        return new ExtractedAnalysis(analysisDate, status, results, issues);
    }

    // Un resultado cualitativo sin unidad ni rango es habitual (contrato, sección 9).
    private static boolean isNumeric(AnalysisValueType type) {
        return type == AnalysisValueType.NUMERIC || type == AnalysisValueType.NUMERIC_BOUND;
    }
}
