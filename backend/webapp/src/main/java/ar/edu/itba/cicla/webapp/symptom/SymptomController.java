package ar.edu.itba.cicla.webapp.symptom;

import ar.edu.itba.cicla.interfaces.symptom.SymptomService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import ar.edu.itba.cicla.webapp.error.ApiError;
import jakarta.validation.Valid;
import java.time.LocalDate;
import java.util.List;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/symptoms")
public class SymptomController {
    private final SymptomService service;

    public SymptomController(SymptomService service) {
        this.service = service;
    }

    @GetMapping
    public List<SymptomResponse> list(@RequestParam(required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date) {
        return service.list(CurrentPatient.id(), date).stream().map(SymptomResponse::from).toList();
    }

    @PostMapping
    public ResponseEntity<SymptomResponse> create(@Valid @RequestBody CreateSymptomRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED).body(SymptomResponse.from(service.create(CurrentPatient.id(), request.date(), request.symptom())));
    }

    @PatchMapping("/{id}")
    public ResponseEntity<?> update(@PathVariable long id,
                                    @Valid @RequestBody UpdateSymptomRequest request) {
        return service.update(CurrentPatient.id(), id, request.symptom())
                .<ResponseEntity<?>>map(symptom -> ResponseEntity.ok(SymptomResponse.from(symptom)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("SYMPTOM_NOT_FOUND", "No se encontró el síntoma.")));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<?> delete(@PathVariable long id) {
        return service.delete(CurrentPatient.id(), id)
                ? ResponseEntity.noContent().build()
                : ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("SYMPTOM_NOT_FOUND", "No se encontró el síntoma."));
    }
}
