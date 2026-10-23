package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.study.OtherStudy;
import ar.edu.itba.cicla.model.study.StudyCategory;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import java.util.Map;
import ar.edu.itba.cicla.webapp.analysis.ApiError;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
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
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.MissingRequestHeaderException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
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
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.multipart.MultipartException;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.multipart.support.MissingServletRequestPartException;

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

    @GetMapping("/{studyId}/document")
    public ResponseEntity<?> document(@PathVariable long studyId) {
        return service.findDocumentByStudyId(CurrentPatient.id(), studyId)
                .<ResponseEntity<?>>map(document -> ResponseEntity.ok()
                        .contentType(MediaType.APPLICATION_PDF)
                        .contentLength(document.content().length)
                        .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                                .filename(document.metadata().fileName(), StandardCharsets.UTF_8).build().toString())
                        .body(document.content()))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("STUDY_NOT_FOUND", "No se encontró el estudio.")));
    }

    @DeleteMapping("/{studyId}")
    public ResponseEntity<?> delete(@PathVariable long studyId) {
        return service.deleteById(CurrentPatient.id(), studyId)
                ? ResponseEntity.noContent().build()
                : ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(ApiError.of("STUDY_NOT_FOUND", "No se encontró el estudio."));
    }

    @PatchMapping("/{studyId}")
    public ResponseEntity<?> update(@PathVariable long studyId, @RequestBody UpdateOtherStudyRequest request) {
        if (request == null) throw new IllegalArgumentException("request is required");
        return service.update(CurrentPatient.id(), studyId, request.name(), request.studyDate(), request.category())
                .<ResponseEntity<?>>map(study -> ResponseEntity.ok(OtherStudyResponse.from(study)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("STUDY_NOT_FOUND", "No se encontró el estudio.")));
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

    @ExceptionHandler(InvalidAnalysisDocumentException.class)
    public ResponseEntity<ApiError> handleInvalidDocument(InvalidAnalysisDocumentException exception) {
        HttpStatus status = switch (exception.reason()) {
            case UNSUPPORTED_DOCUMENT_TYPE -> HttpStatus.UNSUPPORTED_MEDIA_TYPE;
            case DOCUMENT_TOO_LARGE -> HttpStatus.PAYLOAD_TOO_LARGE;
            case INVALID_PDF, PASSWORD_PROTECTED_PDF -> HttpStatus.UNPROCESSABLE_ENTITY;
        };
        return ResponseEntity.status(status).body(ApiError.of(exception.reason().name(), exception.getMessage()));
    }

    @ExceptionHandler(MaxUploadSizeExceededException.class)
    public ResponseEntity<ApiError> handleTooLarge() {
        return ResponseEntity.status(HttpStatus.PAYLOAD_TOO_LARGE)
                .body(ApiError.of("DOCUMENT_TOO_LARGE", "El PDF no puede superar los 10 MB."));
    }

    @ExceptionHandler(DuplicateStudyNameException.class)
    public ResponseEntity<ApiError> handleDuplicateName(DuplicateStudyNameException exception) {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(new ApiError(
                "STUDY_NAME_ALREADY_EXISTS", exception.getMessage(), Map.of("name", exception.getMessage())));
    }

    @ExceptionHandler(IdempotencyKeyReusedException.class)
    public ResponseEntity<ApiError> handleReusedKey() {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(ApiError.of("IDEMPOTENCY_KEY_REUSED",
                "Esta carga ya se usó con otros datos. Volvé a seleccionar el PDF."));
    }

    @ExceptionHandler({IllegalArgumentException.class, MissingRequestHeaderException.class,
            MissingServletRequestPartException.class, MultipartException.class,
            MissingServletRequestParameterException.class, MethodArgumentTypeMismatchException.class,
            HttpMessageNotReadableException.class})
    public ResponseEntity<ApiError> handleInvalidRequest() {
        return ResponseEntity.badRequest().body(ApiError.of("INVALID_REQUEST", "Revisá los datos enviados."));
    }

    private static UUID parseKey(String idempotencyKey) {
        try {
            return UUID.fromString(idempotencyKey.trim());
        } catch (IllegalArgumentException exception) {
            throw new IllegalArgumentException("Idempotency-Key must be a UUID", exception);
        }
    }

    // Algunos clientes envían la ruta completa del archivo; solo se conserva el nombre.
    private static String fileName(MultipartFile document) {
        String original = document.getOriginalFilename();
        if (original == null) return "";
        String name = StringUtils.getFilename(StringUtils.cleanPath(original));
        return name == null ? "" : name;
    }
}
