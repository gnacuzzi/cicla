package ar.edu.itba.cicla.model.analysis;

import java.util.List;
import java.util.Objects;
import java.util.Set;

public record BiomarkerAssociation(AssociationStatus status, AssociationReason reason,
                                   String biomarkerCode, List<String> candidateCodes) {
    public BiomarkerAssociation {
        Objects.requireNonNull(status, "status");
        Objects.requireNonNull(reason, "reason");
        candidateCodes = List.copyOf(Objects.requireNonNull(candidateCodes, "candidateCodes"));
        if (candidateCodes.stream().anyMatch(code -> code == null || code.isBlank())
                || Set.copyOf(candidateCodes).size() != candidateCodes.size()) {
            throw new IllegalArgumentException("Candidate biomarker codes must be unique and non-blank");
        }

        switch (status) {
            case MATCHED -> {
                if (reason != AssociationReason.EXACT_ALIAS_AND_UNIT
                        && reason != AssociationReason.NORMALIZED_ALIAS_AND_UNIT
                        && reason != AssociationReason.ALIAS_WITHOUT_UNIT) {
                    throw new IllegalArgumentException("Invalid reason for a matched association");
                }
                if (biomarkerCode == null || biomarkerCode.isBlank()) {
                    throw new IllegalArgumentException("A matched association requires a biomarker code");
                }
                if (!candidateCodes.isEmpty()) {
                    throw new IllegalArgumentException("A matched association cannot have candidates");
                }
            }
            case AMBIGUOUS -> {
                if (reason != AssociationReason.MULTIPLE_CATALOG_MATCHES
                        && reason != AssociationReason.INSUFFICIENT_SPECIFICITY) {
                    throw new IllegalArgumentException("Invalid reason for an ambiguous association");
                }
                if (biomarkerCode != null) {
                    throw new IllegalArgumentException("An ambiguous association cannot select a biomarker");
                }
            }
            case UNMATCHED -> {
                if (reason != AssociationReason.INCOMPATIBLE_UNIT
                        && reason != AssociationReason.INCOMPATIBLE_CONTEXT
                        && reason != AssociationReason.NO_CATALOG_MATCH) {
                    throw new IllegalArgumentException("Invalid reason for an unmatched association");
                }
                if (biomarkerCode != null || !candidateCodes.isEmpty()) {
                    throw new IllegalArgumentException("An unmatched association cannot have biomarkers");
                }
            }
        }
    }

    public static BiomarkerAssociation matched(AssociationReason reason, String biomarkerCode) {
        return new BiomarkerAssociation(AssociationStatus.MATCHED, reason, biomarkerCode, List.of());
    }

    public static BiomarkerAssociation ambiguous(AssociationReason reason, List<String> candidateCodes) {
        return new BiomarkerAssociation(AssociationStatus.AMBIGUOUS, reason, null, candidateCodes);
    }

    public static BiomarkerAssociation unmatched(AssociationReason reason) {
        return new BiomarkerAssociation(AssociationStatus.UNMATCHED, reason, null, List.of());
    }
}
