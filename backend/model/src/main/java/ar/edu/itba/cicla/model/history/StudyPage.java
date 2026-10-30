package ar.edu.itba.cicla.model.history;

import java.util.List;

public record StudyPage(List<StudySummary> items, long total, String nextCursor, long pendingCount) {
    public StudyPage { items = List.copyOf(items); }
}
