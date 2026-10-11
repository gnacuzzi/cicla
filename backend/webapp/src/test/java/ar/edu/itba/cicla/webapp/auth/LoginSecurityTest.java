package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.model.auth.AccountCredentials;
import ar.edu.itba.cicla.model.auth.LoginResult;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.*;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class LoginSecurityTest {
    @Test void loginLimiterHasSeparateBucketsAndAllowsRetryAfterWindow() throws Exception {
        Clock clock = mock(Clock.class); when(clock.millis()).thenReturn(0L);
        var login = new LoginRateLimitFilter(new ObjectMapper(), clock, 10, 100);
        var registration = new RegistrationRateLimitFilter(new ObjectMapper(), clock, 5, 100);
        var calls = new AtomicInteger();
        for (int i = 0; i <= 10; i++) {
            var request = new MockHttpServletRequest("POST", "/api/auth/login"); request.setServletPath("/api/auth/login");
            request.setRemoteAddr("127.0.0.1"); request.addHeader("X-Forwarded-For", "192.0.2." + i);
            var response = new MockHttpServletResponse();
            login.doFilter(request, response, (req, res) -> calls.incrementAndGet());
            if (i == 10) { assertEquals(429, response.getStatus()); assertEquals("900", response.getHeader("Retry-After")); }
        }
        assertEquals(10, calls.get());
        var request = new MockHttpServletRequest("POST", "/api/auth/register"); request.setServletPath("/api/auth/register"); request.setRemoteAddr("127.0.0.1");
        registration.doFilter(request, new MockHttpServletResponse(), (req, res) -> calls.incrementAndGet());
        assertEquals(11, calls.get());
        request.setServletPath("/api/auth/login"); when(clock.millis()).thenReturn(900_000L);
        login.doFilter(request, new MockHttpServletResponse(), (req, res) -> calls.incrementAndGet());
        assertEquals(12, calls.get());
    }
    @Test void sensitiveRequestAndResponseRepresentationsAreRedacted() {
        assertFalse(new LoginRequest("ana@example.com", "secret-password").toString().contains("secret"));
        assertFalse(new LoginResponse("secret-token", "Bearer", Instant.now(), null).toString().contains("secret"));
        assertFalse(new LoginResult("secret-token", "Bearer", Instant.now(), null).toString().contains("secret"));
        assertFalse(new AccountCredentials(null, "secret-hash").toString().contains("secret"));
    }
}
