package ar.edu.itba.cicla.interfaces.history;

import ar.edu.itba.cicla.model.history.*;

public interface StudyPageService {
    StudyPage get(long patientId, MedicalHistoryQuery query, int limit, String cursor);
}
