package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import java.text.Normalizer;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Clasifica resultados usando solamente un valor y un rango inequivocos del mismo informe. */
final class ResultClassifier {
    private static final Pattern CONDITIONAL_REFERENCE = Pattern.compile(
            "\\b(?:hombres?|mujeres?|masculinos?|masculinas?|femeninos?|femeninas?|edad|anos?|meses|"
                    + "embarazo|embarazada|gestante|trimestres?|ayuno|posprandial|fases?|folicular|lutea|"
                    + "ovulatoria|menopausia|ciclo)\\b");
    private static final Pattern INTERVAL = Pattern.compile(
            "\\d+(?:[.,]\\d+)*\\s*(?:-|–|\\ba\\b|\\bal\\b|\\by\\b)\\s*\\d+(?:[.,]\\d+)*",
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);

    private ResultClassifier() {}

    static NewAnalysisResult classify(NewAnalysisResult result) {
        Classification classification = classificationOf(result);
        return new NewAnalysisResult(result.position(), result.originalName(), result.value(), result.valueType(),
                result.unit(), result.referenceRange(), classification.value(), classification.reason());
    }

    private static Classification classificationOf(NewAnalysisResult result) {
        if (result.valueType() == AnalysisValueType.QUALITATIVE) {
            return unclassified(ClassificationReason.NON_NUMERIC_VALUE);
        }
        if (result.valueType() == AnalysisValueType.NUMERIC_BOUND) {
            return unclassified(ClassificationReason.BOUNDED_VALUE);
        }
        if (result.valueType() != AnalysisValueType.NUMERIC) {
            return unclassified(ClassificationReason.UNPARSABLE_VALUE);
        }

        var value = LaboratoryNumberParser.parse(result.value());
        if (value.isEmpty()) return unclassified(ClassificationReason.UNPARSABLE_VALUE);

        ReferenceRange range = result.referenceRange();
        if (range == null || (!hasText(range.minimum()) && !hasText(range.maximum())
                && !hasText(range.originalText()))) {
            return unclassified(ClassificationReason.MISSING_REFERENCE_RANGE);
        }
        if (isAmbiguous(range.originalText())) {
            return unclassified(ClassificationReason.AMBIGUOUS_REFERENCE_RANGE);
        }

        var minimum = LaboratoryNumberParser.parse(range.minimum());
        var maximum = LaboratoryNumberParser.parse(range.maximum());
        if (minimum.isEmpty() && maximum.isEmpty()) {
            return unclassified(ClassificationReason.UNPARSABLE_REFERENCE_RANGE);
        }
        boolean invalidMinimum = hasText(range.minimum()) && minimum.isEmpty();
        boolean invalidMaximum = hasText(range.maximum()) && maximum.isEmpty();
        boolean unknownMinimumComparator = minimum.isPresent() && range.minimumInclusive() == null;
        boolean unknownMaximumComparator = maximum.isPresent() && range.maximumInclusive() == null;
        boolean reversedInterval = minimum.isPresent() && maximum.isPresent()
                && minimum.orElseThrow().compareTo(maximum.orElseThrow()) > 0;
        if (invalidMinimum || invalidMaximum || unknownMinimumComparator || unknownMaximumComparator
                || reversedInterval) {
            return unclassified(ClassificationReason.UNPARSABLE_REFERENCE_RANGE);
        }

        int minimumComparison = minimum.isEmpty() ? 1 : value.orElseThrow().compareTo(minimum.orElseThrow());
        if (minimum.isPresent() && (minimumComparison < 0
                || (minimumComparison == 0 && Boolean.FALSE.equals(range.minimumInclusive())))) {
            return new Classification(ResultClassification.BELOW_RANGE,
                    ClassificationReason.VALUE_BELOW_MINIMUM);
        }
        int maximumComparison = maximum.isEmpty() ? -1 : value.orElseThrow().compareTo(maximum.orElseThrow());
        if (maximum.isPresent() && (maximumComparison > 0
                || (maximumComparison == 0 && Boolean.FALSE.equals(range.maximumInclusive())))) {
            return new Classification(ResultClassification.ABOVE_RANGE,
                    ClassificationReason.VALUE_ABOVE_MAXIMUM);
        }
        return new Classification(ResultClassification.WITHIN_RANGE, ClassificationReason.VALUE_WITHIN_RANGE);
    }

    private static boolean isAmbiguous(String originalText) {
        if (!hasText(originalText)) return false;
        String normalized = Normalizer.normalize(originalText, Normalizer.Form.NFD)
                .replaceAll("\\p{M}+", "")
                .toLowerCase(Locale.ROOT);
        if (CONDITIONAL_REFERENCE.matcher(normalized).find()) return true;
        Matcher intervals = INTERVAL.matcher(normalized);
        if (!intervals.find()) return false;
        return intervals.find();
    }

    private static Classification unclassified(ClassificationReason reason) {
        return new Classification(ResultClassification.UNCLASSIFIED, reason);
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    private record Classification(ResultClassification value, ClassificationReason reason) {}
}
