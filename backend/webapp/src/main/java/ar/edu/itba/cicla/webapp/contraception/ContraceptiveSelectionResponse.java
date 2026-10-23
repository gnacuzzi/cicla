package ar.edu.itba.cicla.webapp.contraception;

import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;

public record ContraceptiveSelectionResponse(long id, long patientId, String methodCode,
                                             String methodDisplayName, String methodName, boolean methodActive,
                                             String selectedAt, String endedAt, boolean current) {
    public static ContraceptiveSelectionResponse from(ContraceptiveSelection selection) {
        return new ContraceptiveSelectionResponse(selection.id(), selection.patientId(), selection.method().code(),
                selection.method().displayName(), selection.methodName(), selection.method().active(),
                selection.selectedAt().toString(), selection.endedAt() == null ? null : selection.endedAt().toString(),
                selection.current());
    }
}
