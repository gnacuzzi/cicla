package ar.edu.itba.cicla.webapp.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Clock;
import java.time.Instant;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.crypto.password.Pbkdf2PasswordEncoder;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class RegistrationSecurityTest {
    @Test
    void newHashesHaveIndependentSaltsAndLegacyHashesRemainVerifiable() {
        var encoder = new RegistrationConfig().passwordEncoder();
        String password = "  Luna sobre el rio 42!  ";
        String first = encoder.encode(password);
        String second = encoder.encode(password);
        assertNotEquals(first, second);
        assertTrue(first.startsWith("{pbkdf2-sha256-600k}"));
        var explicit = new Pbkdf2PasswordEncoder("", 16, 600_000,
                Pbkdf2PasswordEncoder.SecretKeyFactoryAlgorithm.PBKDF2WithHmacSHA256);
        assertTrue(explicit.matches(password, first.substring(first.indexOf('}') + 1)));
        assertTrue(encoder.matches(password, first));
        assertFalse(encoder.matches(password.strip(), first));
        String legacy = Pbkdf2PasswordEncoder.defaultsForSpringSecurity_v5_8().encode(password);
        assertTrue(encoder.matches(password, legacy));
        assertTrue(encoder.upgradeEncoding(legacy));
    }

    private MockHttpServletRequest request(String ip) {
        var request = new MockHttpServletRequest("POST", "/api/auth/register");
        request.setServletPath("/api/auth/register");
        request.setRemoteAddr(ip);
        return request;
    }

    @Test
    void limiterRejectsBeforeBodyParsingAndAllowsRetryAfterWindow() throws Exception {
        Clock clock = mock(Clock.class);
        when(clock.millis()).thenReturn(0L);
        var filter = new RegistrationRateLimitFilter(new ObjectMapper(), clock, 2, 100);
        var calls = new AtomicInteger();
        for (int i = 0; i < 3; i++) {
            var request = request("127.0.0.1");
            request.addHeader("X-Forwarded-For", "192.0.2." + i);
            request.setContent("not json".getBytes());
            var response = new MockHttpServletResponse();
            filter.doFilter(request, response, (req, res) -> calls.incrementAndGet());
            assertEquals("no-store", response.getHeader("Cache-Control"));
            if (i == 2) {
                assertEquals(429, response.getStatus());
                assertEquals("900", response.getHeader("Retry-After"));
                assertTrue(response.getContentAsString().contains("RATE_LIMITED"));
                assertFalse(response.getContentAsString().contains("not json"));
            }
        }
        assertEquals(2, calls.get());
        when(clock.millis()).thenReturn(900_000L);
        filter.doFilter(request("127.0.0.1"), new MockHttpServletResponse(), (req, res) -> calls.incrementAndGet());
        assertEquals(3, calls.get());
    }

    @Test
    void globalLimitStopsDifferentIpsAndDoesNotAffectCalendar() throws Exception {
        Clock clock = mock(Clock.class);
        when(clock.millis()).thenReturn(0L);
        var filter = new RegistrationRateLimitFilter(new ObjectMapper(), clock, 5, 2);
        var calls = new AtomicInteger();
        for (int i = 0; i < 3; i++) {
            var response = new MockHttpServletResponse();
            filter.doFilter(request("192.0.2." + i), response, (req, res) -> calls.incrementAndGet());
            if (i == 2) assertEquals(429, response.getStatus());
        }
        var calendar = request("192.0.2.3");
        calendar.setServletPath("/api/periods");
        filter.doFilter(calendar, new MockHttpServletResponse(), (req, res) -> calls.incrementAndGet());
        assertEquals(3, calls.get());
        when(clock.millis()).thenReturn(60_000L);
        filter.doFilter(request("192.0.2.4"), new MockHttpServletResponse(), (req, res) -> calls.incrementAndGet());
        assertEquals(4, calls.get());
    }

    @Test
    void concurrentRequestsCannotBypassPerIpLimit() throws Exception {
        var filter = new RegistrationRateLimitFilter(new ObjectMapper(), Clock.systemUTC(), 5, 100);
        var accepted = new AtomicInteger();
        try (var pool = Executors.newFixedThreadPool(8)) {
            var tasks = new java.util.ArrayList<java.util.concurrent.Future<?>>();
            for (int i = 0; i < 20; i++) tasks.add(pool.submit(() -> {
                try {
                    filter.doFilter(request("127.0.0.1"), new MockHttpServletResponse(),
                            (req, res) -> accepted.incrementAndGet());
                } catch (Exception error) { throw new RuntimeException(error); }
            }));
            for (var task : tasks) task.get(10, TimeUnit.SECONDS);
        }
        assertEquals(5, accepted.get());
    }
}
