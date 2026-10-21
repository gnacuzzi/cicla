package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.model.cycle.MenstrualCycle;

public record CycleResponse(String startDate, String endDate) {
    public static CycleResponse from(MenstrualCycle cycle) {
        return new CycleResponse(cycle.startDate().toString(), cycle.endDate().toString());
    }
}
