package ar.edu.itba.cicla.persistence.analysis;

import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashSet;
import java.util.List;

/** Bounds IN parameters; an empty input produces no queries. */
final class JdbcReadBatches {
    private static final int MAX_SIZE = 500;

    private JdbcReadBatches() {}

    static <T> List<List<T>> of(Collection<T> values) {
        var distinct = List.copyOf(new LinkedHashSet<>(values));
        var batches = new ArrayList<List<T>>();
        for (int from = 0; from < distinct.size(); from += MAX_SIZE) {
            batches.add(distinct.subList(from, Math.min(from + MAX_SIZE, distinct.size())));
        }
        return batches;
    }
}
