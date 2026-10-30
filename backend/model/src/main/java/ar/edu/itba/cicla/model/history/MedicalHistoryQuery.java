package ar.edu.itba.cicla.model.history;

import java.time.LocalDate;
import java.util.Objects;
import java.util.Set;

public record MedicalHistoryQuery(LocalDate from, LocalDate to, Set<MedicalHistoryCategory> categories) {
    public MedicalHistoryQuery {
        categories = Set.copyOf(Objects.requireNonNull(categories, "categories"));
        if ((from == null) != (to == null)) {
            throw new IllegalArgumentException("from and to must be provided together");
        }
        if (from != null && from.isAfter(to)) {
            throw new IllegalArgumentException("from must not be after to");
        }
    }

    public static MedicalHistoryQuery all() {
        return new MedicalHistoryQuery(null, null, Set.of());
    }

    public boolean includes(LocalDate date) {
        if (date == null) return from == null;
        return from == null || (!date.isBefore(from) && !date.isAfter(to));
    }

    public boolean overlaps(LocalDate start, LocalDate end) {
        return from == null || (!end.isBefore(from) && !start.isAfter(to));
    }

    public boolean includes(MedicalHistoryCategory category) {
        return categories.isEmpty() || categories.contains(category);
    }
}
