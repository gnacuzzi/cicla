package ar.edu.itba.cicla.services.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomDao;
import ar.edu.itba.cicla.model.symptom.SymptomRecord;
import java.time.LocalDate;
import java.util.Optional;
import java.util.List;
import ar.edu.itba.cicla.model.symptom.DuplicateSymptomException;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class SymptomServiceTest {
    private final SymptomDao dao = mock(SymptomDao.class);
    private final SymptomServiceImpl service = new SymptomServiceImpl(dao);
    private final LocalDate date = LocalDate.of(2026, 10, 8);

    @Test
    void createAndUpdateReuseNormalizationAndAcceptTheMaximumLength() {
        var text = "a".repeat(100);
        var original = new SymptomRecord(7L, 2L, date, text);
        when(dao.create(2L, date, text)).thenReturn(original);
        when(dao.update(2L, 7L, text)).thenReturn(Optional.of(original));
        when(dao.findById(2L, 7L)).thenReturn(Optional.of(original));
        assertEquals(original, service.create(2L, date, "  " + text + "\n"));
        assertEquals(original, service.update(2L, 7L, "  " + text + "\n").orElseThrow());
        verify(dao).create(2L, date, text);
        verify(dao).update(2L, 7L, text);
        verify(dao, times(2)).lockPatient(2L);
        verify(dao, times(2)).findByPatientId(2L, date);
        verify(dao).findById(2L, 7L);
        verifyNoMoreInteractions(dao);
    }

    @ParameterizedTest
    @NullAndEmptySource
    @ValueSource(strings = {" ", "\t\n", "\u2003"})
    void invalidTextNeverReachesPersistence(String text) {
        assertThrows(IllegalArgumentException.class, () -> service.update(2L, 7L, text));
        assertThrows(IllegalArgumentException.class, () -> service.create(2L, date, text));
        verifyNoInteractions(dao);
    }

    @Test
    void oversizedTextAndMissingCreationDateNeverReachPersistence() {
        assertThrows(IllegalArgumentException.class, () -> service.update(2L, 7L, "a".repeat(101)));
        assertThrows(IllegalArgumentException.class, () -> service.create(2L, date, "a".repeat(101)));
        assertThrows(IllegalArgumentException.class, () -> service.create(2L, null, "Dolor"));
        verifyNoInteractions(dao);
    }

    @Test
    void missingOrForeignUpdatesRemainAbsentAndDeletesUseTheAuthenticatedPatient() {
        when(dao.findById(2L, 7L)).thenReturn(Optional.empty());
        assertTrue(service.update(2L, 7L, " Cansancio ").isEmpty());
        when(dao.delete(2L, 7L)).thenReturn(false);
        assertFalse(service.delete(2L, 7L));
        when(dao.delete(2L, 8L)).thenReturn(true);
        assertTrue(service.delete(2L, 8L));
        verify(dao).lockPatient(2L);
        verify(dao).findById(2L, 7L);
        verify(dao).delete(2L, 7L);
        verify(dao).delete(2L, 8L);
        verifyNoMoreInteractions(dao);
    }
    @Test
    void duplicatesIgnoreCaseAndSpacingAndDoNotWrite() {
        var existing = new SymptomRecord(7L, 2L, date, "Dolor de cabeza");
        when(dao.findByPatientId(2L, date)).thenReturn(List.of(existing));
        when(dao.findById(2L, 8L)).thenReturn(Optional.of(new SymptomRecord(8L, 2L, date, "Cansancio")));
        assertThrows(DuplicateSymptomException.class, () -> service.create(2L, date, "  DOLOR   DE CABEZA "));
        assertThrows(DuplicateSymptomException.class, () -> service.update(2L, 8L, "dolor de cabeza"));
        verify(dao, never()).create(anyLong(), any(), anyString());
        verify(dao, never()).update(anyLong(), anyLong(), anyString());
    }

    @Test
    void editingTheSameRecordDoesNotConflictWithItself() {
        var record = new SymptomRecord(7L, 2L, date, "Cansancio");
        when(dao.findById(2L, 7L)).thenReturn(Optional.of(record));
        when(dao.findByPatientId(2L, date)).thenReturn(List.of(record));
        when(dao.update(2L, 7L, "Cansancio")).thenReturn(Optional.of(record));
        assertEquals(record, service.update(2L, 7L, " Cansancio ").orElseThrow());
    }
}
