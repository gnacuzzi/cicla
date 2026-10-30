package ar.edu.itba.cicla.interfaces.history;

import ar.edu.itba.cicla.model.history.MedicalHistory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;

public interface MedicalHistoryService {
    ar.edu.itba.cicla.model.history.MedicalHistoryOverview overview(long patientId, MedicalHistoryQuery query);
    MedicalHistory get(long patientId, MedicalHistoryQuery query);
}
