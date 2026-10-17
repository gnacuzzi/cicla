package ar.edu.itba.cicla.model.analysis;

import java.util.Objects;

public record AnalysisResult(long id, long analysisId, int position, String originalName,
                             String value, AnalysisValueType valueType, String unit,
                             ReferenceRange referenceRange,
                             ResultClassification classification,
                             ClassificationReason classificationReason,
                             BiomarkerAssociation association) {
    public AnalysisResult {
        Objects.requireNonNull(classification, "classification");
        Objects.requireNonNull(classificationReason, "classificationReason");
        Objects.requireNonNull(association, "association");
        if (!classificationReason.isConsistentWith(classification)) {
            throw new IllegalArgumentException("classification reason is inconsistent with classification");
        }
    }

    public AnalysisResult(long id, long analysisId, int position, String originalName,
                          String value, AnalysisValueType valueType, String unit,
                          ReferenceRange referenceRange, ResultClassification classification,
                          BiomarkerAssociation association) {
        this(id, analysisId, position, originalName, value, valueType, unit, referenceRange,
                classification, ClassificationReason.legacyDefault(classification), association);
    }

    public AnalysisResult(long id, long analysisId, int position, String originalName,
                          String value, AnalysisValueType valueType, String unit,
                          ReferenceRange referenceRange,
                          ResultClassification classification) {
        this(id, analysisId, position, originalName, value, valueType, unit, referenceRange,
                classification, ClassificationReason.legacyDefault(classification),
                BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH));
    }

    public AnalysisResult(long id, long analysisId, int position, String originalName,
                          String value, AnalysisValueType valueType, String unit,
                          ReferenceRange referenceRange, ResultClassification classification,
                          String biomarkerCode) {
        this(id, analysisId, position, originalName, value, valueType, unit, referenceRange,
                classification, ClassificationReason.legacyDefault(classification), biomarkerCode == null
                        ? BiomarkerAssociation.unmatched(AssociationReason.NO_CATALOG_MATCH)
                        : BiomarkerAssociation.matched(AssociationReason.NORMALIZED_ALIAS_AND_UNIT,
                                biomarkerCode));
    }

    public String biomarkerCode() {
        return association.biomarkerCode();
    }
}
