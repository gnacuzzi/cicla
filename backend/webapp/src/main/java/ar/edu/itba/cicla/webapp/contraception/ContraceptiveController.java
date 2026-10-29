package ar.edu.itba.cicla.webapp.contraception;

import ar.edu.itba.cicla.interfaces.contraception.ContraceptiveService;
import ar.edu.itba.cicla.model.contraception.ContraceptiveValidationException;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import jakarta.validation.Valid;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/contraception")
public class ContraceptiveController {
    private final ContraceptiveService service;

    public ContraceptiveController(ContraceptiveService service) {
        this.service = service;
    }

    @GetMapping("/methods")
    public List<ContraceptiveMethodResponse> methods() {
        return service.methods().stream().map(ContraceptiveMethodResponse::from).toList();
    }

    @GetMapping("/current")
    public ResponseEntity<ContraceptiveSelectionResponse> current() {
        return service.current(CurrentPatient.id()).map(ContraceptiveSelectionResponse::from)
                .map(ResponseEntity::ok).orElseGet(() -> ResponseEntity.noContent().build());
    }

    @GetMapping("/history")
    public List<ContraceptiveSelectionResponse> history() {
        return service.history(CurrentPatient.id()).stream().map(ContraceptiveSelectionResponse::from).toList();
    }

    @PutMapping("/current")
    public ResponseEntity<?> select(@Valid @RequestBody SelectContraceptiveRequest request) {
        return service.select(CurrentPatient.id(), request.methodCode(), request.methodName())
                .<ResponseEntity<?>>map(selection -> ResponseEntity.ok(ContraceptiveSelectionResponse.from(selection)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND).body(new ContraceptiveErrorResponse(
                        "SELECTION_UNAVAILABLE", "No pudimos guardar la selección. Volvé a cargar las opciones.", Map.of())));
    }

    @ExceptionHandler(ContraceptiveValidationException.class)
    public ResponseEntity<ContraceptiveErrorResponse> handleValidation(ContraceptiveValidationException exception) {
        return ResponseEntity.badRequest().body(new ContraceptiveErrorResponse(
                "VALIDATION_ERROR", exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ContraceptiveErrorResponse> handleInvalidBody() {
        return ResponseEntity.badRequest().body(new ContraceptiveErrorResponse(
                "INVALID_REQUEST", "Revisá los datos de la solicitud.", Map.of()));
    }
}
