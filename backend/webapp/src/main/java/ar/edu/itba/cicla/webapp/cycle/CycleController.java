package ar.edu.itba.cicla.webapp.cycle;

import ar.edu.itba.cicla.interfaces.cycle.CycleService;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import java.util.List;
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
}
