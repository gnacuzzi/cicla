package ar.edu.itba.cicla.webapp.study;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.interfaces.study.OtherStudyService;
import ar.edu.itba.cicla.webapp.auth.LoginRateLimitFilter;
import ar.edu.itba.cicla.webapp.auth.PasswordResetRateLimitFilter;
import ar.edu.itba.cicla.webapp.auth.RegistrationRateLimitFilter;
import ar.edu.itba.cicla.webapp.config.SecurityConfig;
import java.time.Clock;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest(OtherStudyController.class)
@Import({SecurityConfig.class, LoginRateLimitFilter.class, RegistrationRateLimitFilter.class, PasswordResetRateLimitFilter.class})
class OtherStudySecurityTest {
    @Autowired private MockMvc mvc;
    @MockitoBean private OtherStudyService service;
    @MockitoBean private LoginService login;
    @MockitoBean private Clock clock;

    @Test
    void deletionRequiresAnAuthenticatedPatient() throws Exception {
        mvc.perform(delete("/api/other-studies/7")).andExpect(status().isUnauthorized());
        mvc.perform(delete("/api/other-studies/7").header("Authorization", "Bearer expired"))
                .andExpect(status().isUnauthorized());
        verifyNoInteractions(service);
    }

    @Test
    void originalDocumentRequiresAnAuthenticatedPatient() throws Exception {
        mvc.perform(get("/api/other-studies/7/document"))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/other-studies/7/document")
                .header("Authorization", "Bearer expired"))
                .andExpect(status().isUnauthorized());
        verifyNoInteractions(service);
    }

    @Test
    void individualStudyRequiresAnAuthenticatedPatient() throws Exception {
        mvc.perform(get("/api/other-studies/7"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("SESSION_EXPIRED"))
                .andExpect(header().string("WWW-Authenticate", "Bearer"));
        mvc.perform(get("/api/other-studies/7").header("Authorization", "Bearer expired"))
                .andExpect(status().isUnauthorized());
        verify(login).authenticate("expired");
        verifyNoInteractions(service);
    }

    @Test
    void rejectsAnonymousUploadBeforeInvokingService() throws Exception {
        mvc.perform(multipart("/api/other-studies")
                .file(new MockMultipartFile("document", "estudio.pdf", "application/pdf", new byte[]{1}))
                .header("Idempotency-Key", UUID.randomUUID().toString()))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("SESSION_EXPIRED"))
                .andExpect(jsonPath("$.fieldErrors").isEmpty())
                .andExpect(content().contentTypeCompatibleWith("application/json"))
                .andExpect(header().string("Cache-Control", "no-store"))
                .andExpect(header().string("WWW-Authenticate", "Bearer"));
        verifyNoInteractions(service);
    }

    @Test
    void rejectsExpiredSessionBeforeInvokingService() throws Exception {
        mvc.perform(multipart("/api/other-studies")
                .file(new MockMultipartFile("document", "estudio.pdf", "application/pdf", new byte[]{1}))
                .header("Authorization", "Bearer expired")
                .header("Idempotency-Key", UUID.randomUUID().toString()))
                .andExpect(status().isUnauthorized());
        verify(login).authenticate("expired");
        verifyNoInteractions(service);
    }
    @Test
    void anonymousCannotEditAStudy() throws Exception {
        mvc.perform(patch("/api/other-studies/7").contentType("application/json")
                .content("{\"name\":\"Control\",\"studyDate\":\"2026-10-10\",\"category\":\"ULTRASOUND\"}"))
                .andExpect(status().isUnauthorized());
        verifyNoInteractions(service);
    }
}
