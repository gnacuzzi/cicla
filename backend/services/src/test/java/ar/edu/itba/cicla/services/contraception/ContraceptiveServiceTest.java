package ar.edu.itba.cicla.services.contraception;

import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveDao;
import ar.edu.itba.cicla.model.contraception.ContraceptiveMethod;
import ar.edu.itba.cicla.model.contraception.ContraceptiveSelection;
import ar.edu.itba.cicla.model.contraception.ContraceptiveValidationException;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class ContraceptiveServiceTest {
    private final ContraceptiveDao dao = mock(ContraceptiveDao.class);
    private final ContraceptiveServiceImpl service = new ContraceptiveServiceImpl(dao);
    private static final long PATIENT = 7L;
    private static final Instant SELECTED_AT = Instant.parse("2026-10-22T15:00:00Z");

    private ContraceptiveMethod method(String code, boolean active) {
        return new ContraceptiveMethod(code, code, 1, active);
    }

    private ContraceptiveSelection saved(String code, String name) {
        return new ContraceptiveSelection(19L, PATIENT, method(code, true), name, SELECTED_AT, null);
    }

    private ContraceptiveSelection stubSelection(String code, String name) {
        var selection = saved(code, name);
        when(dao.findMethodByCode(code)).thenReturn(Optional.of(selection.method()));
        when(dao.replaceCurrent(PATIENT, code, name)).thenReturn(Optional.of(selection));
        return selection;
    }

    @Test
    void exposesAvailableCatalogOptionsWithoutReorderingOrHardcodingTheCatalog() {
        var options = List.of(method("IUD", true), method("PILL", true));
        when(dao.findAllActiveMethods()).thenReturn(options);
        assertEquals(options, service.methods());
        verify(dao).findAllActiveMethods();
        verifyNoMoreInteractions(dao);
    }

    @Test
    void readsOnlyTheRequestedPatientsCurrentAndHistoricalSelections() {
        var current = saved("PILL", "Nombre A");
        var previous = new ContraceptiveSelection(18L, PATIENT, method("CONDOM", false), null,
                SELECTED_AT.minusSeconds(30), SELECTED_AT);
        when(dao.findCurrent(PATIENT)).thenReturn(Optional.of(current));
        when(dao.findHistory(PATIENT)).thenReturn(List.of(current, previous));
        assertEquals(current, service.current(PATIENT).orElseThrow());
        assertEquals(List.of(current, previous), service.history(PATIENT));
        verify(dao).findCurrent(PATIENT);
        verify(dao).findHistory(PATIENT);
        verifyNoMoreInteractions(dao);
    }

    @Test
    void missingSelectionsRemainUnspecifiedInsteadOfAssumingNone() {
        when(dao.findCurrent(PATIENT)).thenReturn(Optional.empty());
        when(dao.findHistory(PATIENT)).thenReturn(List.of());
        assertTrue(service.current(PATIENT).isEmpty());
        assertTrue(service.history(PATIENT).isEmpty());
        verify(dao, never()).replaceCurrent(anyLong(), any(), any());
    }

    @ParameterizedTest
    @ValueSource(longs = {0, -1, Long.MIN_VALUE})
    void invalidPatientIdsCannotReadOrWritePersistence(long patientId) {
        assertThrows(IllegalArgumentException.class, () -> service.current(patientId));
        assertThrows(IllegalArgumentException.class, () -> service.history(patientId));
        assertThrows(IllegalArgumentException.class, () -> service.select(patientId, "PILL", null));
        verifyNoInteractions(dao);
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {" ", "\t\n", "\u2003", "\u00a0"})
    void missingMethodCodesProduceAFieldErrorWithoutReadingOrWritingTheDatabase(String code) {
        var error = assertThrows(ContraceptiveValidationException.class, () -> service.select(PATIENT, code, null));
        assertTrue(error.fieldErrors().containsKey("methodCode"));
        verifyNoInteractions(dao);
    }

    @ParameterizedTest
    @ValueSource(strings = {"PILL' OR '1'='1", "PILL/OTHER", "PASTILLAS CON NOMBRE", "0PILL", "á", "ABCDEFGHIJKLMNOPQRSTUVWXYZABCDEFGHIJKLMNO"})
    void malformedCodesAreRejectedBeforeCatalogLookup(String code) {
        var error = assertThrows(ContraceptiveValidationException.class, () -> service.select(PATIENT, code, null));
        assertTrue(error.fieldErrors().containsKey("methodCode"));
        verifyNoInteractions(dao);
    }

    @Test
    void normalizesCodesAndNamesWithoutChangingTheNamesCaseOrPunctuation() {
        var expected = stubSelection("PILL", "Nombre A / variante 'B'");
        assertEquals(expected, service.select(PATIENT, "\u00a0pill\n", "\u00a0Nombre\t A   / variante 'B'\n").orElseThrow());
        verify(dao).replaceCurrent(PATIENT, "PILL", "Nombre A / variante 'B'");
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {"   ", "\t\n", "\u2003\u00a0"})
    void optionalBlankNamesArePersistedAsAbsent(String name) {
        var expected = stubSelection("PILL", null);
        assertEquals(expected, service.select(PATIENT, "PILL", name).orElseThrow());
        verify(dao).replaceCurrent(PATIENT, "PILL", null);
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {"   ", "\t\n", "\u2003\u00a0"})
    void otherRequiresANameBeforeAnyDatabaseInteraction(String name) {
        var error = assertThrows(ContraceptiveValidationException.class, () -> service.select(PATIENT, "OTHER", name));
        assertTrue(error.fieldErrors().containsKey("methodName"));
        verifyNoInteractions(dao);
    }

    @Test
    void otherAcceptsANormalizedName() {
        var expected = stubSelection("OTHER", "Método personalizado");
        assertEquals(expected, service.select(PATIENT, "other", " Método   personalizado ").orElseThrow());
    }

    @Test
    void noneIsAnExplicitSelectionAndRejectsANonblankName() {
        var error = assertThrows(ContraceptiveValidationException.class, () -> service.select(PATIENT, "NONE", "Nombre A"));
        assertTrue(error.fieldErrors().containsKey("methodName"));
        verifyNoInteractions(dao);
        var expected = stubSelection("NONE", null);
        assertEquals(expected, service.select(PATIENT, "none", " ").orElseThrow());
    }

    @ParameterizedTest
    @ValueSource(strings = {"a", "é", "💊"})
    void namesAcceptExactly100UnicodeCharacters(String character) {
        String name = character.repeat(100);
        var expected = stubSelection("PILL", name);
        assertEquals(expected, service.select(PATIENT, "PILL", " " + name + " ").orElseThrow());
    }

    @ParameterizedTest
    @ValueSource(strings = {"a", "💊"})
    void namesLongerThan100CharactersDoNotReachTheDao(String character) {
        var error = assertThrows(ContraceptiveValidationException.class,
                () -> service.select(PATIENT, "PILL", character.repeat(101)));
        assertTrue(error.fieldErrors().containsKey("methodName"));
        verifyNoInteractions(dao);
    }

    @ParameterizedTest
    @ValueSource(strings = {"Nombre\u0000A", "Nombre\u001bA", "Nombre\u007fA"})
    void invalidControlCharactersAreRejectedBeforePersistence(String name) {
        var error = assertThrows(ContraceptiveValidationException.class, () -> service.select(PATIENT, "PILL", name));
        assertTrue(error.fieldErrors().containsKey("methodName"));
        verifyNoInteractions(dao);
    }

    @ParameterizedTest
    @ValueSource(strings = {"UNKNOWN", "CONDOM"})
    void unknownOrRetiredCatalogOptionsCannotBeSelected(String code) {
        when(dao.findMethodByCode(code)).thenReturn("CONDOM".equals(code)
                ? Optional.of(method(code, false)) : Optional.empty());
        var error = assertThrows(ContraceptiveValidationException.class, () -> service.select(PATIENT, code, null));
        assertTrue(error.fieldErrors().containsKey("methodCode"));
        verify(dao, never()).replaceCurrent(anyLong(), any(), any());
    }

    @Test
    void catalogControlsWhichMethodsAreAvailable() {
        var expected = stubSelection("NEW_METHOD", null);
        assertEquals(expected, service.select(PATIENT, "NEW_METHOD", null).orElseThrow());
    }

    @Test
    void normalizedSelectionsReuseTheDaosIdempotentSaveWithoutInventingDatesOrRecords() {
        var original = stubSelection("PILL", "Nombre A");
        assertEquals(original, service.select(PATIENT, "pill", " Nombre   A ").orElseThrow());
        assertEquals(original, service.select(PATIENT, "PILL", "Nombre A").orElseThrow());
        verify(dao, times(2)).replaceCurrent(PATIENT, "PILL", "Nombre A");
        verify(dao, never()).findCurrent(anyLong());
    }

    @Test
    void missingPatientsOrConcurrentCatalogChangesRemainAControlledEmptyResult() {
        when(dao.findMethodByCode("PILL")).thenReturn(Optional.of(method("PILL", true)));
        when(dao.replaceCurrent(PATIENT, "PILL", null)).thenReturn(Optional.empty());
        assertTrue(service.select(PATIENT, "PILL", null).isEmpty());
    }

    @Test
    void persistenceFailuresArePropagatedInsteadOfReportingAnUnstoredSelection() {
        when(dao.findMethodByCode("PILL")).thenReturn(Optional.of(method("PILL", true)));
        var failure = new IllegalStateException("Database unavailable");
        when(dao.replaceCurrent(PATIENT, "PILL", "Nombre A")).thenThrow(failure);
        assertSame(failure, assertThrows(IllegalStateException.class, () -> service.select(PATIENT, "PILL", "Nombre A")));
    }
}
