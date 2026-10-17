package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BiomarkerService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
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
    public ResponseEntity<?> findEvolution(@PathVariable String biomarkerCode) {
        return service.findEvolution(CurrentPatient.id(), biomarkerCode)
                .<ResponseEntity<?>>map(evolution -> ResponseEntity.ok(BiomarkerEvolutionResponse.from(evolution)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("BIOMARKER_NOT_FOUND", "No se encontró el biomarcador.")));
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<ApiError> handleInvalidRequest() {
        return ResponseEntity.badRequest()
                .body(ApiError.of("INVALID_REQUEST", "Revisá los datos enviados."));
    }
}
