package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import ar.edu.itba.cicla.webapp.error.ApiError;
import jakarta.validation.Valid;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/other-studies")
public class OtherStudyController {
    private final OtherStudyService service;

    public OtherStudyController(OtherStudyService service) {
        this.service = service;
    }

    @GetMapping
    public List<OtherStudyResponse> list() {
        return service.findByPatientId(CurrentPatient.id()).stream().map(OtherStudyResponse::from).toList();
    }

    @GetMapping("/{studyId}")
    public ResponseEntity<?> findById(@PathVariable long studyId) {
        return service.findById(CurrentPatient.id(), studyId)
                .<ResponseEntity<?>>map(study -> ResponseEntity.ok(OtherStudyResponse.from(study)))
                .orElseGet(OtherStudyController::studyNotFound);
    }

    @GetMapping("/{studyId}/document")
    public ResponseEntity<?> document(@PathVariable long studyId) {
        return service.findDocumentByStudyId(CurrentPatient.id(), studyId)
                .<ResponseEntity<?>>map(document -> ResponseEntity.ok()
                        .contentType(MediaType.APPLICATION_PDF)
                        .contentLength(document.content().length)
                        .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                                .filename(document.metadata().fileName(), StandardCharsets.UTF_8).build().toString())
                        .body(document.content()))
                .orElseGet(OtherStudyController::studyNotFound);
    }

    @DeleteMapping("/{studyId}")
    public ResponseEntity<?> delete(@PathVariable long studyId) {
        return service.deleteById(CurrentPatient.id(), studyId)
                ? ResponseEntity.noContent().build()
                : ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(ApiError.of("STUDY_NOT_FOUND", "No se encontró el estudio."));
    }

    @PatchMapping("/{studyId}")
    public ResponseEntity<?> update(@PathVariable long studyId,
                                    @Valid @RequestBody UpdateOtherStudyRequest request) {
        return service.update(CurrentPatient.id(), studyId, request.name(), request.studyDate(), request.category())
                .<ResponseEntity<?>>map(study -> ResponseEntity.ok(OtherStudyResponse.from(study)))
                .orElseGet(OtherStudyController::studyNotFound);
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<OtherStudyResponse> create(@RequestHeader("Idempotency-Key") String idempotencyKey,
                                                        @RequestPart("document") MultipartFile document,
                                                        @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate studyDate,
                                                        @RequestParam StudyCategory category)
            throws IOException {
        NewAnalysisDocument upload = new NewAnalysisDocument(fileName(document),
                document.getContentType() == null ? "" : document.getContentType(), document.getBytes());
        OtherStudy study = service.upload(CurrentPatient.id(), parseKey(idempotencyKey), upload, studyDate, category);
        // Un reintento devuelve la misma respuesta que la carga original.
        return ResponseEntity.created(URI.create("/api/other-studies/" + study.id()))
                .body(OtherStudyResponse.from(study));
    }

    private static UUID parseKey(String idempotencyKey) {
        try {
            return UUID.fromString(idempotencyKey.trim());
        } catch (IllegalArgumentException exception) {
            throw new IllegalArgumentException("Idempotency-Key must be a UUID", exception);
        }
    }

    private static ResponseEntity<?> studyNotFound() {
        return ResponseEntity.status(HttpStatus.NOT_FOUND)
                .body(ApiError.of("STUDY_NOT_FOUND", "No se encontró el estudio."));
    }

    // Algunos clientes envían la ruta completa del archivo; solo se conserva el nombre.
    private static String fileName(MultipartFile document) {
        String original = document.getOriginalFilename();
        if (original == null) return "";
        String name = StringUtils.getFilename(StringUtils.cleanPath(original));
        return name == null ? "" : name;
    }
}
