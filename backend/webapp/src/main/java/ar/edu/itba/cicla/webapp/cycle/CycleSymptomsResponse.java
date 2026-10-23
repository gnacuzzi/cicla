package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.model.cycle.CycleSymptoms;
import ar.edu.itba.cicla.model.cycle.SymptomFrequency;
import ar.edu.itba.cicla.webapp.symptom.SymptomResponse;
import java.util.List;

public record CycleSymptomsResponse(String startDate, String endDate, String throughDate,
                                    List<SymptomResponse> symptoms, List<SymptomFrequency> frequencies) {
    public static CycleSymptomsResponse from(CycleSymptoms summary) {
        return new CycleSymptomsResponse(summary.startDate().toString(),
                summary.endDate() == null ? null : summary.endDate().toString(),
                summary.throughDate().toString(), summary.symptoms().stream().map(SymptomResponse::from).toList(),
                summary.frequencies());
    }
}
