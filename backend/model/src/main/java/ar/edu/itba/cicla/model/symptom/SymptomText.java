package ar.edu.itba.cicla.model.symptom;

import java.util.Locale;

public final class SymptomText {
    private SymptomText() {}

    public static String normalize(String text) {
        return text.strip().replaceAll("(?U)\\s+", " ");
    }

    public static String key(String text) {
        return normalize(text).toLowerCase(Locale.ROOT);
    }
}
