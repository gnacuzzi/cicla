package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.junit.jupiter.api.Assertions.assertEquals;

class ResultClassifierTest {
    @ParameterizedTest
    @CsvSource({
            "69,BELOW_RANGE,VALUE_BELOW_MINIMUM",
            "70,WITHIN_RANGE,VALUE_WITHIN_RANGE",
            "85,WITHIN_RANGE,VALUE_WITHIN_RANGE",
            "100,WITHIN_RANGE,VALUE_WITHIN_RANGE",
            "101,ABOVE_RANGE,VALUE_ABOVE_MAXIMUM"
    })
    void classifiesExactNumbersAgainstAnInclusiveInterval(
            String value, ResultClassification classification, ClassificationReason reason) {
        var result = numeric(value, new ReferenceRange("70", "100", "70-100 mg/dL"));

        var classified = ResultClassifier.classify(result);

        assertEquals(classification, classified.classification());
        assertEquals(reason, classified.classificationReason());
    }

    @Test
    void understandsDecimalCommaAndThousandsSeparators() {
        var result = numeric("4.500.000", new ReferenceRange("4.000.000", "5.200.000",
                "4.000.000 a 5.200.000 /mm3"));

        var classified = ResultClassifier.classify(result);

        assertEquals(ResultClassification.WITHIN_RANGE, classified.classification());
        assertEquals(ClassificationReason.VALUE_WITHIN_RANGE, classified.classificationReason());
    }

    @Test
    void classifiesAgainstExplicitSingleBounds() {
        var belowMinimum = ResultClassifier.classify(numeric("89",
                new ReferenceRange("90", null, "mayor a 90")));
        var withinLowerBound = ResultClassifier.classify(numeric("90",
                new ReferenceRange("90", null, "mayor o igual a 90")));
        var aboveMaximum = ResultClassifier.classify(numeric("201",
                new ReferenceRange(null, "200", "menor a 200")));

        assertEquals(ResultClassification.BELOW_RANGE, belowMinimum.classification());
        assertEquals(ResultClassification.WITHIN_RANGE, withinLowerBound.classification());
        assertEquals(ResultClassification.ABOVE_RANGE, aboveMaximum.classification());
    }

    @ParameterizedTest
    @CsvSource({
            "Fase folicular: 20-140; fase lutea: 35-250",
            "Mujeres: 12-16; Hombres: 13-17",
            "Embarazo: 0,2-3,0",
            "En ayuno: 70-99",
            "Menores de 50 años: 10-20",
            "10-20; 30-40"
    })
    void leavesConditionalOrAlternativeRangesUnclassified(String originalRange) {
        var result = numeric("15", new ReferenceRange(null, null, originalRange));

        var classified = ResultClassifier.classify(result);

        assertEquals(ResultClassification.UNCLASSIFIED, classified.classification());
        assertEquals(ClassificationReason.AMBIGUOUS_REFERENCE_RANGE, classified.classificationReason());
    }

    @Test
    void doesNotTrustStructuredBoundsWhenTheOriginalRangeIsConditional() {
        var result = numeric("78", new ReferenceRange("20", "140",
                "Fase folicular: 20-140; fase lutea: 35-250"));

        var classified = ResultClassifier.classify(result);

        assertEquals(ResultClassification.UNCLASSIFIED, classified.classification());
        assertEquals(ClassificationReason.AMBIGUOUS_REFERENCE_RANGE, classified.classificationReason());
    }

    @ParameterizedTest
    @CsvSource({
            "QUALITATIVE,Negativo,NON_NUMERIC_VALUE",
            "NUMERIC_BOUND,<15,BOUNDED_VALUE",
            "UNKNOWN,no se lee,UNPARSABLE_VALUE"
    })
    void explainsValuesThatCannotBeClassified(AnalysisValueType type, String value,
                                               ClassificationReason reason) {
        var result = new NewAnalysisResult(0, "Resultado", value, type, null,
                new ReferenceRange("10", "20", "10-20"), ResultClassification.ABOVE_RANGE);

        var classified = ResultClassifier.classify(result);

        assertEquals(ResultClassification.UNCLASSIFIED, classified.classification());
        assertEquals(reason, classified.classificationReason());
    }

    @Test
    void distinguishesMissingAndUnparsableRanges() {
        var missing = ResultClassifier.classify(numeric("15", null));
        var unparsable = ResultClassifier.classify(numeric("15",
                new ReferenceRange(null, null, "Valor deseable")));
        var reversed = ResultClassifier.classify(numeric("15",
                new ReferenceRange("20", "10", "20-10")));

        assertEquals(ClassificationReason.MISSING_REFERENCE_RANGE, missing.classificationReason());
        assertEquals(ClassificationReason.UNPARSABLE_REFERENCE_RANGE, unparsable.classificationReason());
        assertEquals(ClassificationReason.UNPARSABLE_REFERENCE_RANGE, reversed.classificationReason());
    }

    private static NewAnalysisResult numeric(String value, ReferenceRange range) {
        return new NewAnalysisResult(0, "Resultado", value, AnalysisValueType.NUMERIC, "mg/dL", range,
                ResultClassification.UNCLASSIFIED);
    }
}
