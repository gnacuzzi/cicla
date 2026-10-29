package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.interfaces.analysis.BloodAnalysisService;
import ar.edu.itba.cicla.model.analysis.AnalysisDocument;
import ar.edu.itba.cicla.model.analysis.AnalysisStatus;
import ar.edu.itba.cicla.model.analysis.BloodAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.PendingAnalysisResultUpdate;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.analysis.exception.BloodAnalysisValidationException;
import ar.edu.itba.cicla.webapp.auth.CurrentPatient;
import jakarta.validation.Valid;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.MissingRequestHeaderException;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.multipart.MultipartException;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.multipart.support.MissingServletRequestPartException;

@RestController
@RequestMapping("/api/analyses")
public class BloodAnalysisController {
    private final BloodAnalysisService service;

    public BloodAnalysisController(BloodAnalysisService service) {
        this.service = service;
    }

    @GetMapping
    public List<BloodAnalysisResponse> list(@RequestParam(required = false) String status) {
        List<BloodAnalysis> analyses = switch (status == null ? "CONFIRMED" : status) {
            case "CONFIRMED" -> service.listConfirmed(CurrentPatient.id());
            case "PENDING_REVIEW" -> service.listPending(CurrentPatient.id());
            default -> throw new IllegalArgumentException("Unsupported analysis status");
        };
        return analyses.stream()
                .map(BloodAnalysisResponse::from)
                .toList();
    }

    @GetMapping("/{analysisId}")
    public ResponseEntity<?> findById(@PathVariable long analysisId) {
        return service.findById(CurrentPatient.id(), analysisId)
                .<ResponseEntity<?>>map(analysis -> ResponseEntity.ok(BloodAnalysisResponse.from(analysis)))
                .orElseGet(BloodAnalysisController::analysisNotFound);
    }

    @GetMapping("/{analysisId}/document")
    public ResponseEntity<?> findDocument(@PathVariable long analysisId) {
        return service.findDocumentByAnalysisId(CurrentPatient.id(), analysisId)
                .<ResponseEntity<?>>map(BloodAnalysisController::documentResponse)
                .orElseGet(BloodAnalysisController::analysisNotFound);
    }

    @DeleteMapping("/{analysisId}")
    public ResponseEntity<?> delete(@PathVariable long analysisId) {
        if (!service.deleteById(CurrentPatient.id(), analysisId)) return analysisNotFound();
        return ResponseEntity.noContent().build();
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<BloodAnalysisResponse> create(@RequestHeader("Idempotency-Key") String idempotencyKey,
                                                        @RequestPart("document") MultipartFile document)
            throws IOException {
        NewAnalysisDocument upload = new NewAnalysisDocument(fileName(document),
                document.getContentType() == null ? "" : document.getContentType(), document.getBytes());
        BloodAnalysis analysis = service.upload(CurrentPatient.id(), parseKey(idempotencyKey), upload);
        // Un reintento devuelve la misma respuesta que la carga original.
        return ResponseEntity.created(URI.create("/api/analyses/" + analysis.id()))
                .body(BloodAnalysisResponse.from(analysis));
    }

    @PatchMapping("/{analysisId}")
    public ResponseEntity<?> update(@PathVariable long analysisId,
                                    @Valid @RequestBody UpdateBloodAnalysisRequest request) {
        long patientId = CurrentPatient.id();
        List<PendingAnalysisResultUpdate> updates = request.toUpdates();
        Optional<BloodAnalysis> current = service.findById(patientId, analysisId);
        if (current.isEmpty()) return analysisNotFound();

        Optional<BloodAnalysis> updated = current.orElseThrow().status() == AnalysisStatus.CONFIRMED
                ? service.updateConfirmed(patientId, analysisId, request.analysisDate(), updates)
                : service.updatePending(patientId, analysisId, request.analysisDate(), updates);
        return updated
                .<ResponseEntity<?>>map(analysis -> ResponseEntity.ok(BloodAnalysisResponse.from(analysis)))
                .orElseGet(BloodAnalysisController::analysisNotFound);
    }

    @PutMapping("/{analysisId}/confirmation")
    public ResponseEntity<?> confirm(@PathVariable long analysisId,
                                     @Valid @RequestBody UpdateBloodAnalysisRequest request) {
        return service.confirm(CurrentPatient.id(), analysisId, request.analysisDate(), request.toResults())
                .<ResponseEntity<?>>map(analysis -> ResponseEntity.ok(BloodAnalysisResponse.from(analysis)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(ApiError.of("ANALYSIS_NOT_FOUND", "No se encontró el análisis.")));
    }

    @ExceptionHandler(BloodAnalysisValidationException.class)
    public ResponseEntity<ApiError> handleValidation(BloodAnalysisValidationException exception) {
        return ResponseEntity.badRequest().body(new ApiError(
                "VALIDATION_ERROR", exception.getMessage(), exception.fieldErrors()));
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

    @ExceptionHandler(IdempotencyKeyReusedException.class)
    public ResponseEntity<ApiError> handleReusedKey() {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(ApiError.of("IDEMPOTENCY_KEY_REUSED",
                "Esta carga ya se usó con otro archivo. Volvé a seleccionar el PDF."));
    }

    @ExceptionHandler({IllegalArgumentException.class, MissingRequestHeaderException.class,
            MissingServletRequestPartException.class, MultipartException.class,
            HttpMessageNotReadableException.class})
    public ResponseEntity<ApiError> handleInvalidRequest() {
        return ResponseEntity.badRequest().body(ApiError.of("INVALID_REQUEST", "Revisá los datos enviados."));
    }

    @ExceptionHandler(IllegalStateException.class)
    public ResponseEntity<ApiError> handleInvalidState() {
        return ResponseEntity.status(HttpStatus.CONFLICT)
                .body(ApiError.of("INVALID_ANALYSIS_STATE",
                        "El análisis cambió de estado. Volvé a cargarlo e intentá nuevamente."));
    }

    private static UUID parseKey(String idempotencyKey) {
        try {
            return UUID.fromString(idempotencyKey.trim());
        } catch (IllegalArgumentException exception) {
            throw new IllegalArgumentException("Idempotency-Key must be a UUID", exception);
        }
    }

    private static ResponseEntity<byte[]> documentResponse(AnalysisDocument document) {
        ContentDisposition disposition = ContentDisposition.attachment()
                .filename(document.metadata().fileName(), StandardCharsets.UTF_8)
                .build();
        byte[] content = document.content();
        return ResponseEntity.ok()
                .contentType(MediaType.APPLICATION_PDF)
                .contentLength(content.length)
                .header(HttpHeaders.CONTENT_DISPOSITION, disposition.toString())
                .body(content);
    }

    private static ResponseEntity<ApiError> analysisNotFound() {
        return ResponseEntity.status(HttpStatus.NOT_FOUND)
                .body(ApiError.of("ANALYSIS_NOT_FOUND", "No se encontró el análisis."));
    }

    // Algunos clientes envían la ruta completa del archivo; solo se conserva el nombre.
    private static String fileName(MultipartFile document) {
        String original = document.getOriginalFilename();
        if (original == null) return "";
        String name = StringUtils.getFilename(StringUtils.cleanPath(original));
        return name == null ? "" : name;
    }
}
