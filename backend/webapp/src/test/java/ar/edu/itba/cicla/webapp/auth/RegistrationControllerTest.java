package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.RegistrationException;
import ar.edu.itba.cicla.interfaces.auth.PatientAccountDao;
import ar.edu.itba.cicla.interfaces.auth.VerificationService;
import ar.edu.itba.cicla.services.auth.RegistrationServiceImpl;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Map;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.password.Pbkdf2PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class RegistrationControllerTest {
    private PatientAccountDao repository;
    private MockMvc mvc;
    private final ObjectMapper json = new ObjectMapper();
    private final Pbkdf2PasswordEncoder encoder = Pbkdf2PasswordEncoder.defaultsForSpringSecurity_v5_8();

    @BeforeEach
    void setup() {
        repository = mock(PatientAccountDao.class);
        when(repository.create(anyString(), anyString(), any(), anyString(), anyString())).thenReturn(2L);
        var service = new RegistrationServiceImpl(repository, new SpringPasswordHasher(encoder),
                Clock.fixed(Instant.parse("2026-10-10T12:00:00Z"), ZoneOffset.UTC), mock(VerificationService.class),
                mock(org.springframework.transaction.PlatformTransactionManager.class));
        mvc = MockMvcBuilders.standaloneSetup(new RegistrationController(service))
                .setControllerAdvice(new ar.edu.itba.cicla.webapp.config.RequestValidationExceptionHandler())
                .build();
    }

    private java.util.HashMap<String, String> valid() {
        return new java.util.HashMap<>(Map.of("firstName", " Ana ", "lastName", " Pérez ",
                "email", " ANA@EXAMPLE.COM ", "birthDate", "2000-03-15", "password", "  secreto  "));
    }

    @Test
    void createsPendingAccountWithNormalizedDataAndPreservesPassword() throws Exception {
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(valid())))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.id").value(2))
                .andExpect(jsonPath("$.firstName").value("Ana"))
                .andExpect(jsonPath("$.lastName").value("Pérez"))
                .andExpect(jsonPath("$.email").value("ana@example.com"))
                .andExpect(jsonPath("$.birthDate").value("2000-03-15"))
                .andExpect(jsonPath("$.status").value("PENDING_VERIFICATION"))
                .andExpect(jsonPath("$.password").doesNotExist())
                .andExpect(jsonPath("$.passwordHash").doesNotExist())
                .andExpect(jsonPath("$.token").doesNotExist());
        var hash = org.mockito.ArgumentCaptor.forClass(String.class);
        verify(repository).create(eq("Ana"), eq("Pérez"), eq(java.time.LocalDate.of(2000, 3, 15)),
                eq("ana@example.com"), hash.capture());
        assertTrue(encoder.matches("  secreto  ", hash.getValue()));
        assertFalse(encoder.matches("secreto", hash.getValue()));
    }

    @Test
    void rejectsEveryMissingFieldBeforePersistence() throws Exception {
        for (String field : valid().keySet()) {
            var body = valid(); body.remove(field);
            mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                    .andExpect(jsonPath("$.fieldErrors." + field).exists());
        }
        verifyNoInteractions(repository);
    }

    @Test
    void rejectsInvalidValuesAndLengths() throws Exception {
        Map<String, java.util.List<String>> cases = Map.of(
                "firstName", java.util.List.of(" ", "a".repeat(101)),
                "lastName", java.util.List.of(" ", "a".repeat(101)),
                "email", java.util.List.of("bad", "a..b@example.com", "a@-example.com", "a".repeat(243) + "@example.com"),
                "birthDate", java.util.List.of("2026-10-11", "0000-01-01"),
                "password", java.util.List.of("short", "a".repeat(129), " ".repeat(8)));
        for (var entry : cases.entrySet()) for (String value : entry.getValue()) {
            var body = valid(); body.put(entry.getKey(), value);
            mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.fieldErrors." + entry.getKey()).exists());
        }
        verifyNoInteractions(repository);
    }

    @Test
    void distinguishesRequiredFieldsFromLimitsAndFutureBirthDate() throws Exception {
        Map<String, Map<String, String>> cases = Map.of(
                "firstName", Map.of("", "Debés completar el nombre.", "a".repeat(101), "El nombre no puede superar los 100 caracteres."),
                "lastName", Map.of("", "Debés completar el apellido.", "a".repeat(101), "El apellido no puede superar los 100 caracteres."),
                "email", Map.of("", "Debés completar el email.", "bad", "Ingresá un email válido."),
                "birthDate", Map.of("2026-10-11", "La fecha de nacimiento no puede ser posterior a hoy."),
                "password", Map.of("", "Debés completar la contraseña.", "short", "La contraseña debe tener al menos 8 caracteres.", "a".repeat(129), "La contraseña no puede superar los 128 caracteres."));
        for (var field : cases.entrySet()) for (var example : field.getValue().entrySet()) {
            var body = valid(); body.put(field.getKey(), example.getKey());
            mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.fieldErrors." + field.getKey()).value(example.getValue()));
        }
        verifyNoInteractions(repository);
    }

    @Test
    void acceptsBoundariesAndDoesNotRequireMinimumAge() throws Exception {
        var body = valid();
        body.put("firstName", "a".repeat(100)); body.put("lastName", "b");
        body.put("birthDate", "2026-10-10"); body.put("password", "a".repeat(128));
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body)))
                .andExpect(status().isCreated());
        body.put("password", "Luna!7R4");
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body)))
                .andExpect(status().isCreated());
    }

    @Test
    void blocksCommonPasswordsBeforePersistence() throws Exception {
        for (String password : new String[]{"12345678", "Password123", "  QWERTY123  ", "contraseña"}) {
            var body = valid(); body.put("password", password);
            mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.fieldErrors.password").value("Esa contraseña es muy común. Elegí otra más difícil de adivinar."));
        }
        verifyNoInteractions(repository);
    }

    @Test
    void handlesDuplicateEmailWithFieldError() throws Exception {
        when(repository.create(anyString(), anyString(), any(), anyString(), anyString()))
                .thenThrow(new ar.edu.itba.cicla.model.auth.DuplicateEmailException());
        mvc.perform(post("/api/auth/register").contentType("application/json").content(json.writeValueAsString(valid())))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.fieldErrors.email").exists());
    }

    @Test
    void invalidJsonAndImpossibleDateHaveControlledErrors() throws Exception {
        for (String body : new String[]{"null", "{", "{\"birthDate\":\"bad\"}", "{\"birthDate\":\"2026-02-30\"}"}) {
            mvc.perform(post("/api/auth/register").contentType("application/json").content(body))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        }
    }
}
