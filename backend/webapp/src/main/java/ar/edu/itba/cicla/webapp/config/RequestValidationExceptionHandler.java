package ar.edu.itba.cicla.webapp.config;

import ar.edu.itba.cicla.model.analysis.exception.BloodAnalysisValidationException;
import ar.edu.itba.cicla.model.analysis.exception.IdempotencyKeyReusedException;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.analysis.exception.PdfProcessingException;
import ar.edu.itba.cicla.model.analysis.exception.StaleAnalysisVersionException;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.model.contraception.ContraceptiveValidationException;
import ar.edu.itba.cicla.model.study.exception.DuplicateStudyNameException;
import ar.edu.itba.cicla.model.symptom.DuplicateSymptomException;
import ar.edu.itba.cicla.webapp.error.ApiError;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.validation.ObjectError;
import org.springframework.web.bind.MissingRequestHeaderException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.multipart.MultipartException;
import org.springframework.web.multipart.support.MissingServletRequestPartException;

@RestControllerAdvice
public class RequestValidationExceptionHandler {

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ApiError> handle(MethodArgumentNotValidException exception) {
        Map<String, String> fieldErrors = new LinkedHashMap<>();
        exception.getBindingResult().getAllErrors().stream()
                .sorted(Comparator.comparingInt(RequestValidationExceptionHandler::priority))
                .forEach(error -> fieldErrors.putIfAbsent(field(error), message(error)));

        return ResponseEntity.badRequest().body(new ApiError(
                "VALIDATION_ERROR", "Revisá los datos del formulario.", fieldErrors));
    }

    @ExceptionHandler(BloodAnalysisValidationException.class)
    public ResponseEntity<ApiError> handleBloodAnalysisValidation(BloodAnalysisValidationException exception) {
        return ResponseEntity.badRequest().body(new ApiError(
                "VALIDATION_ERROR", exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(ContraceptiveValidationException.class)
    public ResponseEntity<ApiError> handleContraceptiveValidation(ContraceptiveValidationException exception) {
        return ResponseEntity.badRequest().body(new ApiError(
                "VALIDATION_ERROR", exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(RegistrationException.class)
    public ResponseEntity<ApiError> handleRegistration(RegistrationException exception) {
        HttpStatus status = switch (exception.code()) {
            case "INVALID_CREDENTIALS" -> HttpStatus.UNAUTHORIZED;
            case "EMAIL_NOT_VERIFIED" -> HttpStatus.FORBIDDEN;
            case "PATIENT_NOT_FOUND" -> HttpStatus.NOT_FOUND;
            case "EMAIL_ALREADY_EXISTS" -> HttpStatus.CONFLICT;
            case "MAIL_SEND_FAILED", "MAIL_NOT_CONFIGURED" -> HttpStatus.SERVICE_UNAVAILABLE;
            default -> HttpStatus.BAD_REQUEST;
        };
        return ResponseEntity.status(status)
                .body(new ApiError(exception.code(), exception.getMessage(), exception.fieldErrors()));
    }

    @ExceptionHandler(InvalidAnalysisDocumentException.class)
    public ResponseEntity<ApiError> handleInvalidDocument(InvalidAnalysisDocumentException exception) {
        HttpStatus status = switch (exception.reason()) {
            case UNSUPPORTED_DOCUMENT_TYPE -> HttpStatus.UNSUPPORTED_MEDIA_TYPE;
            case DOCUMENT_TOO_LARGE -> HttpStatus.PAYLOAD_TOO_LARGE;
            case INVALID_PDF, PASSWORD_PROTECTED_PDF, PDF_PROCESSING_LIMIT_EXCEEDED -> HttpStatus.UNPROCESSABLE_ENTITY;
        };
        return ResponseEntity.status(status).body(ApiError.of(exception.reason().name(), exception.getMessage()));
    }

    @ExceptionHandler(PdfProcessingException.class)
    public ResponseEntity<ApiError> handlePdfProcessing(PdfProcessingException exception) {
        var status = exception.reason() == PdfProcessingException.Reason.PDF_PROCESSING_TIMEOUT
                ? HttpStatus.GATEWAY_TIMEOUT : HttpStatus.SERVICE_UNAVAILABLE;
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
                "Esta carga ya se usó con otros datos. Volvé a seleccionar el PDF."));
    }

    @ExceptionHandler(DuplicateStudyNameException.class)
    public ResponseEntity<ApiError> handleDuplicateStudyName(DuplicateStudyNameException exception) {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(new ApiError(
                "STUDY_NAME_ALREADY_EXISTS", exception.getMessage(), Map.of("name", exception.getMessage())));
    }

    @ExceptionHandler(DuplicateSymptomException.class)
    public ResponseEntity<ApiError> handleDuplicateSymptom() {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(ApiError.of(
                "DUPLICATE_SYMPTOM", "Este síntoma ya está registrado para ese día."));
    }

    @ExceptionHandler(StaleAnalysisVersionException.class)
    public ResponseEntity<ApiError> handleStaleVersion(StaleAnalysisVersionException exception) {
        return ResponseEntity.status(HttpStatus.CONFLICT)
                .body(ApiError.of("STALE_ANALYSIS_VERSION", exception.getMessage()));
    }

    @ExceptionHandler({IllegalArgumentException.class, MissingRequestHeaderException.class,
            MissingServletRequestPartException.class, MultipartException.class,
            MissingServletRequestParameterException.class, MethodArgumentTypeMismatchException.class,
            HttpMessageNotReadableException.class})
    public ResponseEntity<ApiError> handleInvalidRequest() {
        return ResponseEntity.badRequest().body(ApiError.of("INVALID_REQUEST", "Revisá los datos enviados."));
    }

    private static int priority(ObjectError error) {
        return switch (error.getCode() == null ? "" : error.getCode()) {
            case "NotNull", "NotBlank", "NotEmpty" -> 0;
            case "Size" -> 1;
            case "Email", "NormalizedEmail", "Pattern", "Positive" -> 2;
            default -> 3;
        };
    }

    private static String field(ObjectError error) {
        return error instanceof FieldError fieldError ? fieldError.getField() : error.getObjectName();
    }

    private static String message(ObjectError error) {
        return error.getDefaultMessage() == null ? "El valor no es válido." : error.getDefaultMessage();
    }
}
