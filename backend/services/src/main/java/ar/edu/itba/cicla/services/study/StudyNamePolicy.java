package ar.edu.itba.cicla.services.study;

import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.util.function.Predicate;

/** Elección de nombre; la consulta de ocupación conserva la comparación de persistencia. */
final class StudyNamePolicy {
    private StudyNamePolicy() {}

    static String availableInitialName(String base, Predicate<String> nameExists) {
        String name = base;
        for (int number = 2; nameExists.test(name); number++) {
            String suffix = " (" + number + ")";
            int limit = Math.min(base.length(), ValidationLimits.STUDY_NAME_MAX_LENGTH - suffix.length());
            if (limit > 0 && Character.isHighSurrogate(base.charAt(limit - 1))) limit--;
            name = base.substring(0, limit) + suffix;
        }
        return name;
    }
}
