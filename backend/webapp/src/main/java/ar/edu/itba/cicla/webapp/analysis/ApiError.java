package ar.edu.itba.cicla.webapp.analysis;

import java.util.Map;

public record ApiError(String code, String message, Map<String, String> fieldErrors) {
    public static ApiError of(String code, String message) {
        return new ApiError(code, message, Map.of());
    }
}
