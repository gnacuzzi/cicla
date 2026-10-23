package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import java.time.Instant;
import java.time.LocalDate;

public record OtherStudyResponse(long id, String name, DocumentResponse document, Instant createdAt,
                                 LocalDate studyDate, StudyCategory category) {
    public static OtherStudyResponse from(OtherStudy study) {
        var document = study.document();
        return new OtherStudyResponse(study.id(), study.name(),
                new DocumentResponse(document.id(), document.fileName(), document.contentType(), document.sizeBytes()),
                study.createdAt(), study.studyDate(), study.category());
    }

    public record DocumentResponse(long id, String fileName, String contentType, long sizeBytes) {}
}
