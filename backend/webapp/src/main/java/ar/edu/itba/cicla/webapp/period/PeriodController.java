package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import ar.edu.itba.cicla.webapp.error.ApiError;
import jakarta.validation.Valid;
import java.time.LocalDate;
import java.util.List;
import org.springframework.format.annotation.DateTimeFormat;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/periods")
public class PeriodController {

    private final PeriodService periodService;

    public PeriodController(PeriodService periodService) {
        this.periodService = periodService;
    }

    @GetMapping
    public List<PeriodResponse> listPeriods(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return periodService.list(CurrentPatient.id(), from, to).stream().map(PeriodResponse::from).toList();
    }

    @PostMapping
    public ResponseEntity<PeriodResponse> createPeriod(@Valid @RequestBody CreatePeriodRequest request) {
        PeriodResponse response = PeriodResponse.from(periodService.create(CurrentPatient.id(), request.startDate()));
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    @PutMapping
    public List<PeriodResponse> replacePeriods(@Valid @RequestBody ReplacePeriodsRequest request) {
        return periodService.replaceAll(CurrentPatient.id(), request.toRanges()).stream()
                .map(PeriodResponse::from)
                .toList();
    }

    @PatchMapping("/{id}")
    public ResponseEntity<?> updatePeriod(@PathVariable long id,
                                          @Valid @RequestBody UpdatePeriodRequest request) {
        return periodService.update(CurrentPatient.id(), id, request.startDate(), request.endDate())
                .<ResponseEntity<?>>map(period -> ResponseEntity.ok(PeriodResponse.from(period)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("PERIOD_NOT_FOUND", "No se encontró el período.")));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<?> deletePeriod(@PathVariable long id) {
        return periodService.delete(CurrentPatient.id(), id)
                ? ResponseEntity.noContent().build()
                : ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("PERIOD_NOT_FOUND", "No se encontró el período."));
    }
}
