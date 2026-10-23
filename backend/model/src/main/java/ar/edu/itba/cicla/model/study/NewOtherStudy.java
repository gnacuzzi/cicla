package ar.edu.itba.cicla.model.study;

import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import java.time.LocalDate;
import java.util.Objects;
import java.util.UUID;

public record NewOtherStudy(UUID idempotencyKey, NewAnalysisDocument document,
                            LocalDate studyDate, StudyCategory category) {
    public NewOtherStudy {
        Objects.requireNonNull(idempotencyKey, "idempotencyKey");
        Objects.requireNonNull(document, "document");
        Objects.requireNonNull(studyDate, "studyDate");
        Objects.requireNonNull(category, "category");
    }
}
