package ar.edu.itba.cicla.interfaces.history;

import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;

public interface MedicalHistoryService {
    MedicalHistory get(long patientId, MedicalHistoryQuery query);
}
