package ar.edu.itba.cicla.interfaces.cycle;

import ar.edu.itba.cicla.model.cycle.MenstrualCycle;
import java.util.List;

public interface CycleService {
    List<MenstrualCycle> recentCompleted(long patientId);
}
