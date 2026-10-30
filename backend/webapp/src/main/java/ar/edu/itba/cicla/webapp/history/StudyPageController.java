package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.interfaces.history.StudyPageService;
import ar.edu.itba.cicla.model.history.*;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/medical-history/studies")
public class StudyPageController {
    private final StudyPageService service;
    public StudyPageController(StudyPageService service) { this.service = service; }

    @GetMapping
    public Page get(@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                    @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                    @RequestParam(defaultValue = "") Set<MedicalHistoryCategory> categories,
                    @RequestParam(defaultValue = "20") int limit,
                    @RequestParam(required = false) String cursor) {
        var page = service.get(CurrentPatient.id(), new MedicalHistoryQuery(from, to, categories), limit, cursor);
        return new Page(page.items().stream().map(StudySummaryResponse::from).toList(),
                page.total(), page.nextCursor(), page.pendingCount());
    }

    public record Page(List<StudySummaryResponse> items, long total, String nextCursor, long pendingCount) {}
}
