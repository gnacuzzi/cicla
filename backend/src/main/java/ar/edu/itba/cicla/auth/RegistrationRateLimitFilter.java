package ar.edu.itba.cicla.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.time.Clock;
import java.util.HashMap;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/** Bounded, process-local limiter. Reverse proxies must impose their own client limits. */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 10)
public class RegistrationRateLimitFilter extends OncePerRequestFilter {
    private static final long IP_WINDOW = 15 * 60_000L;
    private static final long GLOBAL_WINDOW = 60_000L;
    private static final int MAX_TRACKED_IPS = 10_000;
    private final Map<String, Bucket> clients = new HashMap<>();
    private final ObjectMapper json;
    private final Clock clock;
    private final int perIpLimit;
    private final int globalLimit;
    private Bucket global;

    public RegistrationRateLimitFilter(ObjectMapper json, Clock clock,
            @Value("${cicla.registration.per-ip-limit:5}") int perIpLimit,
            @Value("${cicla.registration.global-limit:100}") int globalLimit) {
        if (perIpLimit < 1 || globalLimit < 1) throw new IllegalArgumentException("Limits must be positive");
        this.json = json;
        this.clock = clock;
        this.perIpLimit = perIpLimit;
        this.globalLimit = globalLimit;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !"POST".equals(request.getMethod())
                || !("/api/auth/register".equals(request.getServletPath())
                || "/api/auth/resend-verification".equals(request.getServletPath())
                || "/verify-email/resend".equals(request.getServletPath()));
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
            FilterChain chain) throws ServletException, IOException {
        // Never trust user-provided X-Forwarded-For to bypass the limiter.
        long retryAfter = acquire(request.getRemoteAddr());
        response.setHeader("Cache-Control", "no-store");
        if (retryAfter > 0) {
            response.setStatus(429);
            response.setHeader("Retry-After", Long.toString(retryAfter));
            response.setContentType("application/json");
            response.setCharacterEncoding("UTF-8");
            json.writeValue(response.getWriter(), new RegistrationController.RegistrationError(
                    "RATE_LIMITED", "Hiciste demasiados intentos. Esperá unos minutos y volvé a intentar.",
                    Map.of()));
            return;
        }
        chain.doFilter(request, response);
    }

    private synchronized long acquire(String address) {
        long now = clock.millis();
        clients.values().removeIf(bucket -> now >= bucket.expiresAt);
        if (global == null || now >= global.expiresAt) global = new Bucket(now + GLOBAL_WINDOW);
        Bucket client = clients.get(address);
        long wait = 0;
        if (global.count >= globalLimit) wait = global.expiresAt - now;
        if (client != null && client.count >= perIpLimit) wait = Math.max(wait, client.expiresAt - now);
        if (client == null && clients.size() >= MAX_TRACKED_IPS) wait = Math.max(wait, IP_WINDOW);
        if (wait > 0) return Math.max(1, (wait + 999) / 1000);
        if (client == null) {
            client = new Bucket(now + IP_WINDOW);
            clients.put(address, client);
        }
        client.count++;
        global.count++;
        return 0;
    }

    private static final class Bucket {
        private final long expiresAt;
        private int count;
        private Bucket(long expiresAt) { this.expiresAt = expiresAt; }
    }
}
