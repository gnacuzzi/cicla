package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.auth.PasswordResetService;
import ar.edu.itba.cicla.model.auth.PasswordResetResult;
import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.webapp.config.SecurityConfig;
import java.time.Clock;
import java.util.Map;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import static org.hamcrest.Matchers.*;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest({PasswordResetController.class, PasswordResetPageController.class})
@Import({SecurityConfig.class, LoginRateLimitFilter.class, RegistrationRateLimitFilter.class, PasswordResetRateLimitFilter.class})
class PasswordResetControllerTest {
    private static final String TOKEN = "a".repeat(43);
    private static final AtomicLong TIME = new AtomicLong();
    @Autowired private MockMvc mvc;
    @MockitoBean private PasswordResetService service;
    @MockitoBean private LoginService login;
    @MockitoBean private Clock clock;

    @BeforeEach
    void setup() {
        // Expire the shared limiter buckets between tests in the cached MVC context.
        when(clock.millis()).thenReturn(TIME.addAndGet(900_000));
    }

    @Test
    void anonymousRecoveryRequestReturnsGenericResponseAndNoCredentials() throws Exception {
        mvc.perform(post("/api/auth/forgot-password").contentType("application/json")
                        .content("{\"email\":\"ana@example.com\"}"))
                .andExpect(status().isAccepted()).andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(jsonPath("$.code").value("PASSWORD_RESET_REQUESTED"))
                .andExpect(jsonPath("$.token").doesNotExist()).andExpect(jsonPath("$.email").doesNotExist())
                .andExpect(jsonPath("$.patient").doesNotExist());
        verify(service).request("ana@example.com");
    }

    @ParameterizedTest
    @ValueSource(strings = {"{", "null", "[]"})
    void malformedJsonIsControlledAndNeverReachesService(String body) throws Exception {
        for (String path : new String[]{"/api/auth/forgot-password", "/api/auth/reset-password"}) {
            mvc.perform(post(path).contentType("application/json").content(body))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"))
                    .andExpect(header().string("Cache-Control", "no-store"));
        }
        verifyNoInteractions(service);
    }

    @Test
    void validationErrorsPreserveFieldMessages() throws Exception {
        doThrow(new RegistrationException("VALIDATION_ERROR", "Revisá los datos del formulario.",
                Map.of("email", "Debés completar el email."))).when(service).request(null);
        mvc.perform(post("/api/auth/forgot-password").contentType("application/json").content("{}"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.fieldErrors.email").value("Debés completar el email."));
        when(service.reset(TOKEN, "short")).thenThrow(new RegistrationException("VALIDATION_ERROR", "Revisá los datos.",
                Map.of("password", "La contraseña debe tener al menos 8 caracteres.")));
        mvc.perform(post("/api/auth/reset-password").contentType("application/json")
                        .content("{\"token\":\"" + TOKEN + "\",\"password\":\"short\"}"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.fieldErrors.password").exists());
    }

    @ParameterizedTest
    @ValueSource(strings = {"MAIL_NOT_CONFIGURED", "MAIL_SEND_FAILED"})
    void mailErrorsReturnServiceUnavailable(String code) throws Exception {
        doThrow(new RegistrationException(code, "No pudimos enviar el correo.", Map.of())).when(service).request(anyString());
        mvc.perform(post("/api/auth/forgot-password").contentType("application/json").content("{\"email\":\"ana@example.com\"}"))
                .andExpect(status().isServiceUnavailable()).andExpect(jsonPath("$.code").value(code));
        mvc.perform(post("/reset-password/request").contentType("application/x-www-form-urlencoded").param("email", "ana@example.com"))
                .andExpect(status().isServiceUnavailable()).andExpect(content().contentTypeCompatibleWith("text/html"));
    }

    @ParameterizedTest
    @CsvSource({"PENDING,200,PASSWORD_RESET_PENDING", "EXPIRED,410,RESET_TOKEN_EXPIRED",
            "USED,410,RESET_TOKEN_USED", "INVALID,400,INVALID_RESET_TOKEN"})
    void inspectionIsPublicAndNeverResetsPassword(PasswordResetResult result, int status, String code) throws Exception {
        when(service.inspect(TOKEN)).thenReturn(result);
        mvc.perform(get("/api/auth/reset-password").param("token", TOKEN))
                .andExpect(status().is(status)).andExpect(jsonPath("$.code").value(code))
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(header().string("Referrer-Policy", "no-referrer"));
        verify(service, never()).reset(anyString(), anyString());
    }

    @ParameterizedTest
    @CsvSource({"RESET,200,PASSWORD_RESET", "EXPIRED,410,RESET_TOKEN_EXPIRED",
            "USED,410,RESET_TOKEN_USED", "INVALID,400,INVALID_RESET_TOKEN"})
    void resetMapsResultAndPreservesPasswordWhitespace(PasswordResetResult result, int status, String code) throws Exception {
        when(service.reset(TOKEN, "  Secure choice 9!  ")).thenReturn(result);
        mvc.perform(post("/api/auth/reset-password").contentType("application/json")
                        .content("{\"token\":\"" + TOKEN + "\",\"password\":\"  Secure choice 9!  \"}"))
                .andExpect(status().is(status)).andExpect(jsonPath("$.code").value(code))
                .andExpect(jsonPath("$.accessToken").doesNotExist()).andExpect(jsonPath("$.password").doesNotExist());
        verify(service).reset(TOKEN, "  Secure choice 9!  ");
    }

    @Test
    void landingShowsProtectedFormWithoutConsumingToken() throws Exception {
        when(service.inspect(TOKEN)).thenReturn(PasswordResetResult.PENDING);
        mvc.perform(get("/reset-password").param("token", TOKEN))
                .andExpect(status().isOk()).andExpect(content().contentTypeCompatibleWith("text/html"))
                .andExpect(content().string(containsString("autocomplete=\"new-password\"")))
                .andExpect(content().string(containsString("action=\"/reset-password\"")))
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(header().string("Referrer-Policy", "no-referrer"))
                .andExpect(header().string("X-Frame-Options", "DENY"))
                .andExpect(header().string("Content-Security-Policy", containsString("form-action 'self'")));
        verify(service, never()).reset(anyString(), anyString());
    }

    @ParameterizedTest
    @CsvSource({"EXPIRED,410", "USED,410", "INVALID,400"})
    void unusableLinksOfferNewEmailInsteadOfPasswordForm(PasswordResetResult result, int status) throws Exception {
        when(service.inspect(TOKEN)).thenReturn(result);
        mvc.perform(get("/reset-password").param("token", TOKEN))
                .andExpect(status().is(status)).andExpect(content().string(containsString("/reset-password/request")))
                .andExpect(content().string(not(containsString("name=\"password\""))));
    }

    @Test
    void formRequiresMatchingPasswordsAndNeverReflectsPassword() throws Exception {
        when(service.inspect(TOKEN)).thenReturn(PasswordResetResult.PENDING);
        mvc.perform(post("/reset-password").contentType("application/x-www-form-urlencoded")
                        .param("token", TOKEN).param("password", "secret-value").param("confirmPassword", "different-value"))
                .andExpect(status().isBadRequest()).andExpect(content().string(containsString("Las contrase&ntilde;as no coinciden.")))
                .andExpect(content().string(not(containsString("secret-value"))));
        verify(service, never()).reset(anyString(), anyString());
    }

    @Test
    void formValidationErrorsAreEscapedAndPasswordIsCleared() throws Exception {
        when(service.reset(TOKEN, "secret-value")).thenThrow(new RegistrationException("VALIDATION_ERROR", "<script>alert(1)</script>",
                Map.of("password", "Elegí otra contraseña.")));
        mvc.perform(post("/reset-password").contentType("application/x-www-form-urlencoded")
                        .param("token", TOKEN).param("password", "secret-value").param("confirmPassword", "secret-value"))
                .andExpect(status().isBadRequest()).andExpect(content().string(not(containsString("<script>"))))
                .andExpect(content().string(containsString("&lt;script&gt;")))
                .andExpect(content().string(not(containsString("secret-value"))));
    }

    @Test
    void formConfirmationResetsPasswordAndOffersLogin() throws Exception {
        when(service.reset(TOKEN, "Secure choice 9!")).thenReturn(PasswordResetResult.RESET);
        mvc.perform(post("/reset-password").contentType("application/x-www-form-urlencoded")
                        .param("token", TOKEN).param("password", "Secure choice 9!").param("confirmPassword", "Secure choice 9!"))
                .andExpect(status().isOk()).andExpect(content().string(containsString("Tu contrase&ntilde;a fue actualizada")))
                .andExpect(content().string(not(containsString(TOKEN))));
    }

    @Test
    void webRecoveryRequestUsesSameGenericResponse() throws Exception {
        mvc.perform(post("/reset-password/request").contentType("application/x-www-form-urlencoded").param("email", "ana@example.com"))
                .andExpect(status().isAccepted()).andExpect(content().string(containsString("Si el email corresponde a una cuenta")));
        verify(service).request("ana@example.com");
    }

    @Test
    void recoveryLimiterCoversAllPostRoutesAndReturnsCorsReadableError() throws Exception {
        String[] paths = {"/api/auth/forgot-password", "/api/auth/reset-password", "/reset-password", "/reset-password/request"};
        for (int i = 0; i < 10; i++) {
            // Even malformed requests consume the shared recovery limit before body parsing.
            mvc.perform(post(paths[i % paths.length]).servletPath(paths[i % paths.length]).contentType("text/plain").content("invalid"))
                    .andExpect(status().isUnsupportedMediaType());
        }
        mvc.perform(post("/api/auth/forgot-password").servletPath("/api/auth/forgot-password").header("Origin", "http://localhost:3000")
                        .header("X-Forwarded-For", "192.0.2.1").contentType("application/json").content("{}"))
                .andExpect(status().isTooManyRequests()).andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(header().string("Retry-After", "900"))
                .andExpect(header().string("Access-Control-Allow-Origin", "http://localhost:3000"));
        verifyNoInteractions(service);
    }

    @Test
    void corsPreflightIsAllowedAndOtherAccountRoutesRemainPrivate() throws Exception {
        mvc.perform(options("/api/auth/forgot-password").header("Origin", "http://localhost:3000")
                        .header("Access-Control-Request-Method", "POST").header("Access-Control-Request-Headers", "Content-Type"))
                .andExpect(status().isOk());
        mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/logout")).andExpect(status().isUnauthorized());
    }

    @Test
    void sensitiveRequestRepresentationsAreRedacted() {
        assertFalse(new PasswordResetController.ResetRequest("secret-token", "secret-password").toString().contains("secret"));
        assertFalse(new PasswordResetController.RecoveryRequest("ana@example.com").toString().contains("ana"));
    }
}
