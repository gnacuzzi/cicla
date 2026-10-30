package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.interfaces.cycle.CycleService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import ar.edu.itba.cicla.webapp.error.ApiError;
import java.util.List;
import java.time.LocalDate;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/cycles")
public class CycleController {
    private final CycleService service;

    public CycleController(CycleService service) {
        this.service = service;
    }

    @GetMapping("/recent")
    public List<CycleResponse> recentCompleted() {
        return service.recentCompleted(CurrentPatient.id()).stream()
                .map(CycleResponse::from).toList();
    }

    @GetMapping("/summary")
    public CycleSummaryResponse summary() {
        return CycleSummaryResponse.from(service.summary(CurrentPatient.id()));
    }

    @GetMapping("/{startDate}/symptoms")
    public ResponseEntity<?> symptoms(
            @PathVariable @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate startDate) {
        return service.symptoms(CurrentPatient.id(), startDate)
                .<ResponseEntity<?>>map(cycle -> ResponseEntity.ok(CycleSymptomsResponse.from(cycle)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("CYCLE_NOT_FOUND", "No se encontró el ciclo.")));
    }
}
