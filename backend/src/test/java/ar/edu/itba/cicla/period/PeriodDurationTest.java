package ar.edu.itba.cicla.period;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.assertEquals;

class PeriodDurationTest {
    @org.junit.jupiter.api.BeforeEach
    void authenticate() {
        var patient = new ar.edu.itba.cicla.auth.SessionPatient(1L, "Ana", "Pérez", "ana@example.com", null, "VERIFIED");
        org.springframework.security.core.context.SecurityContextHolder.getContext().setAuthentication(
            org.springframework.security.authentication.UsernamePasswordAuthenticationToken.authenticated(
                new ar.edu.itba.cicla.auth.PatientIdentity(patient, java.time.Instant.now().plusSeconds(3600)), null, java.util.List.of()));
    }
    @org.junit.jupiter.api.AfterEach
    void clearIdentity() { org.springframework.security.core.context.SecurityContextHolder.clearContext(); }

    @Test
    void assignsFiveDaysWithoutReceivingADurationFromThePatient() {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public PeriodResponse create(long patientId, LocalDate startDate, int durationDays) {
                assertEquals(1L, patientId);
                assertEquals(5, durationDays);
                return new PeriodResponse(1L, patientId, startDate.toString(), durationDays);
            }
        };
        var period = new PeriodService(repository).create(LocalDate.of(2026, 12, 30));
        assertEquals("2027-01-03", period.endDate());
    }

    @Test
    void includesTheStartAndHandlesLeapDay() {
        var period = new PeriodResponse(1L, 1L, "2024-02-27", 5);
        assertEquals("2024-03-02", period.endDate());
    }
}
