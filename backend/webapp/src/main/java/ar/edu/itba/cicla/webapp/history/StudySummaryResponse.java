package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.model.history.StudySummary;
import ar.edu.itba.cicla.webapp.study.OtherStudyResponse;
import ar.edu.itba.cicla.webapp.analysis.BloodAnalysisResponse;
import java.time.LocalDate;

public record StudySummaryResponse(String type, long id, LocalDate date,
        BloodAnalysisResponse.DocumentResponse document, long resultCount, OtherStudyResponse otherStudy) {
    static StudySummaryResponse from(StudySummary study) {
        var d = study.document();
        return new StudySummaryResponse(study.type().name(), study.id(), study.date(),
                new BloodAnalysisResponse.DocumentResponse(d.id(), d.fileName(), d.contentType(), d.sizeBytes()),
                study.resultCount(), study.otherStudy() == null ? null : OtherStudyResponse.from(study.otherStudy()));
    }
}
