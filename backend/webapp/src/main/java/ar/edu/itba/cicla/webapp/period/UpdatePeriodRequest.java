package ar.edu.itba.cicla.webapp.period;

import java.time.LocalDate;

public record UpdatePeriodRequest(LocalDate startDate, LocalDate endDate) {}
