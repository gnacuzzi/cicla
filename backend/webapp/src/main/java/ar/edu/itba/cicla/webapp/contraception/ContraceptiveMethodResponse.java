package ar.edu.itba.cicla.webapp.contraception;

import ar.edu.itba.cicla.model.contraception.ContraceptiveMethod;

public record ContraceptiveMethodResponse(String code, String displayName) {
    public static ContraceptiveMethodResponse from(ContraceptiveMethod method) {
        return new ContraceptiveMethodResponse(method.code(), method.displayName());
    }
}
