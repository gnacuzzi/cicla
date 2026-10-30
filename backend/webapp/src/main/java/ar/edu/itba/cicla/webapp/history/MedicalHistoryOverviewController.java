package ar.edu.itba.cicla.webapp.history;

import ar.edu.itba.cicla.interfaces.history.MedicalHistoryService;
import ar.edu.itba.cicla.model.history.*;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import ar.edu.itba.cicla.webapp.contraception.ContraceptiveSelectionResponse;
import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/medical-history/summary")
public class MedicalHistoryOverviewController {
    private final MedicalHistoryService service;
    public MedicalHistoryOverviewController(MedicalHistoryService service) { this.service = service; }

    @GetMapping
    public Overview get(@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
                        @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
                        @RequestParam(defaultValue = "") Set<MedicalHistoryCategory> categories) {
        var data = service.overview(CurrentPatient.id(), new MedicalHistoryQuery(from, to, categories));
        return new Overview(data.currentContraceptive() == null ? null : ContraceptiveSelectionResponse.from(data.currentContraceptive()),
                data.menstruations().stream().map(MedicalHistoryResponse.MenstruationResponse::from).toList(),
                data.biomarkers().stream().map(MedicalHistoryResponse.BiomarkerResponse::from).toList(),
                data.studySummaries().stream().map(StudySummaryResponse::from).toList(), data.studyCount(), data.pendingCount());
    }

    public record Overview(ContraceptiveSelectionResponse currentContraceptive,
            List<MedicalHistoryResponse.MenstruationResponse> menstruations,
            List<MedicalHistoryResponse.BiomarkerResponse> biomarkers,
            List<StudySummaryResponse> studySummaries, long studyCount, long pendingCount) {}
}
