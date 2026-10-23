package ar.edu.itba.cicla.webapp.contraception;

import java.util.Map;

public record ContraceptiveErrorResponse(String code, String message, Map<String, String> fieldErrors) {}
