package ar.edu.itba.cicla.webapp.period;

import ar.edu.itba.cicla.interfaces.period.PeriodService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/periods")
public class PeriodController {

    private final PeriodService periodService;

    public PeriodController(PeriodService periodService) {
        this.periodService = periodService;
    }

    @GetMapping
    public List<PeriodResponse> listPeriods() {
        return periodService.list(CurrentPatient.id()).stream().map(PeriodResponse::from).toList();
    }

    @PostMapping
    public ResponseEntity<PeriodResponse> createPeriod(@RequestBody CreatePeriodRequest request) {
        PeriodResponse response = PeriodResponse.from(periodService.create(CurrentPatient.id(), request.startDate()));
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<Void> handleBadRequest() {
        return ResponseEntity.badRequest().build();
    }

    @PatchMapping("/{id}")
    public ResponseEntity<PeriodResponse> updatePeriodEnd(@PathVariable long id,
                                                         @RequestBody UpdatePeriodEndRequest request) {
        return periodService.updateEnd(CurrentPatient.id(), id, request.endDate())
                .map(PeriodResponse::from)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.notFound().build());
    }
}
