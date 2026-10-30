package ar.edu.itba.cicla.model.history;

import ar.edu.itba.cicla.model.analysis.AnalysisDocumentMetadata;
import ar.edu.itba.cicla.model.study.OtherStudy;
import java.time.LocalDate;

/** List projection: no result collection, extraction issues or PDF bytes. */
public record StudySummary(MedicalHistory.Study.Type type, long id, LocalDate date,
                           AnalysisDocumentMetadata document, long resultCount, OtherStudy otherStudy) {}
