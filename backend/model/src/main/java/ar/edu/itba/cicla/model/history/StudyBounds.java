package ar.edu.itba.cicla.model.history;

/** Insertion fences captured on the first page; not a cross-request database snapshot. */
public record StudyBounds(long analysisId, long otherStudyId, long pendingCount) {}
