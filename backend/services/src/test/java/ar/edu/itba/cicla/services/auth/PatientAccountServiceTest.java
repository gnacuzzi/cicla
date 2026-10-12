package ar.edu.itba.cicla.services.auth;

import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.model.auth.PatientAccount;
import ar.edu.itba.cicla.model.auth.UpdatePatientData;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class PatientAccountServiceTest {
    private static final ZoneId ZONE = ZoneId.of("America/Argentina/Buenos_Aires");
    private final PatientAccountDao dao = mock(PatientAccountDao.class);

    @Test
    void normalizesAndUpdatesProfile() {
        var birthDate = LocalDate.of(2000, 3, 15);
        var updated = new PatientAccount(7L, "Ana", "Pérez", "ana@example.com", birthDate, "VERIFIED");
        when(dao.updateProfile(7L, "Ana", "Pérez", birthDate)).thenReturn(Optional.of(updated));
        assertEquals(updated, service().updateProfile(7L, new UpdatePatientData(" Ana ", " Pérez ", birthDate)));
    }

    @Test
    void invalidProfileDoesNotReachPersistence() {
        var error = assertThrows(RegistrationException.class,
                () -> service().updateProfile(7L, new UpdatePatientData(" ", "a".repeat(101), LocalDate.of(2026, 10, 13))));
        assertEquals(3, error.fieldErrors().size());
        assertThrows(RegistrationException.class,
                () -> service().updateProfile(7L, new UpdatePatientData("Ana", "Pérez", null)));
        verifyNoInteractions(dao);
    }

    @Test
    void missingProfileHasControlledError() {
        var birthDate = LocalDate.of(2000, 3, 15);
        when(dao.updateProfile(7L, "Ana", "Pérez", birthDate)).thenReturn(Optional.empty());
        var error = assertThrows(RegistrationException.class,
                () -> service().updateProfile(7L, new UpdatePatientData("Ana", "Pérez", birthDate)));
        assertEquals("PATIENT_NOT_FOUND", error.code());
    }

    @ParameterizedTest
    @CsvSource({
            "2000-10-12, 2026-10-11, 25",
            "2000-10-12, 2026-10-12, 26",
            "2000-10-12, 2026-10-13, 26",
            "2026-10-12, 2026-10-12, 0",
            "2000-02-29, 2025-02-28, 24",
            "2000-02-29, 2025-03-01, 25",
            "2000-02-29, 2024-02-29, 24"
    })
    void calculatesCompletedYears(String birthDate, String today, int expectedAge) {
        when(dao.findBirthDateByPatientId(7L)).thenReturn(Optional.of(LocalDate.parse(birthDate)));
        Clock clock = Clock.fixed(LocalDate.parse(today).atStartOfDay(ZONE).toInstant(), ZONE);

        assertEquals(Optional.of(expectedAge),
                new PatientAccountServiceImpl(dao, clock).findAgeByPatientId(7L));
    }

    @Test
    void usesTheLocalDateOfTheConfiguredClock() {
        when(dao.findBirthDateByPatientId(7L)).thenReturn(Optional.of(LocalDate.of(2000, 10, 12)));
        Clock clock = Clock.fixed(Instant.parse("2026-10-12T02:30:00Z"), ZONE);

        assertEquals(Optional.of(25), new PatientAccountServiceImpl(dao, clock).findAgeByPatientId(7L));
    }

    @Test
    void returnsEmptyWhenNoBirthDateIsAvailable() {
        when(dao.findBirthDateByPatientId(7L)).thenReturn(Optional.empty());

        assertTrue(service().findAgeByPatientId(7L).isEmpty());
    }

    @Test
    void rejectsFutureBirthDates() {
        when(dao.findBirthDateByPatientId(7L)).thenReturn(Optional.of(LocalDate.of(2026, 10, 13)));

        assertThrows(IllegalStateException.class, () -> service().findAgeByPatientId(7L));
    }

    @Test
    void rejectsInvalidPatientIdsBeforeQueryingPersistence() {
        assertThrows(IllegalArgumentException.class, () -> service().findAgeByPatientId(0));
        assertThrows(IllegalArgumentException.class, () -> service().findAgeByPatientId(-1));

        verifyNoInteractions(dao);
    }

    private PatientAccountServiceImpl service() {
        return new PatientAccountServiceImpl(dao,
                Clock.fixed(Instant.parse("2026-10-12T15:00:00Z"), ZONE));
    }
}
