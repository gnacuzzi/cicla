package ar.edu.itba.cicla.model.history;

import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import java.util.List;

public record MedicalHistoryOverview(ContraceptiveSelection currentContraceptive,
        List<MedicalHistory.Menstruation> menstruations, List<MedicalHistory.Biomarker> biomarkers,
        List<StudySummary> studySummaries, long studyCount, long pendingCount) {
    public MedicalHistoryOverview {
        menstruations = List.copyOf(menstruations);
        biomarkers = List.copyOf(biomarkers);
        studySummaries = List.copyOf(studySummaries);
    }
}
