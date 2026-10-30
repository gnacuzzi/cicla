package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import ar.edu.itba.cicla.webapp.error.ApiError;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/biomarkers")
public class BiomarkerController {
    private final BiomarkerService service;

    public BiomarkerController(BiomarkerService service) {
        this.service = service;
    }

    @GetMapping("/{biomarkerCode}/evolution")
    public ResponseEntity<?> findEvolution(@PathVariable String biomarkerCode,
            @org.springframework.web.bind.annotation.RequestParam(required = false)
            @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate from,
            @org.springframework.web.bind.annotation.RequestParam(required = false)
            @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate to) {
        var query = new ar.edu.itba.cicla.model.history.MedicalHistoryQuery(from, to, java.util.Set.of());
        var found = from == null ? service.findEvolution(CurrentPatient.id(), biomarkerCode)
                : service.findEvolution(CurrentPatient.id(), biomarkerCode, query);
        return found
                .<ResponseEntity<?>>map(evolution -> ResponseEntity.ok(BiomarkerEvolutionResponse.from(evolution)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("BIOMARKER_NOT_FOUND", "No se encontró el biomarcador.")));
    }

}
