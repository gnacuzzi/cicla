package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.interfaces.history.MedicalHistoryService;
import ar.edu.itba.cicla.model.history.MedicalHistoryCategory;
import ar.edu.itba.cicla.model.history.MedicalHistoryQuery;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import java.time.LocalDate;
import java.util.Set;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/medical-history")
public class MedicalHistoryController {
    private final MedicalHistoryService service;

    public MedicalHistoryController(MedicalHistoryService service) {
        this.service = service;
    }

    @GetMapping
    public MedicalHistoryResponse get(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(defaultValue = "") Set<MedicalHistoryCategory> categories) {
        return MedicalHistoryResponse.from(service.get(CurrentPatient.id(),
                new MedicalHistoryQuery(from, to, categories)));
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<Void> badRequest() {
        return ResponseEntity.badRequest().build();
    }
}
