package ar.edu.itba.cicla.interfaces.history;

import ar.edu.itba.cicla.model.history.*;
import java.util.List;

public interface StudyPageDao {
    StudyBounds bounds(long patientId);
    long count(long patientId, MedicalHistoryQuery query, StudyBounds bounds);
    /** Filters and insertion fences precede the keyset predicate and SQL LIMIT. */
    List<StudySummary> list(long patientId, MedicalHistoryQuery query, StudyBounds bounds,
                            StudyPosition after, int limit);
}
