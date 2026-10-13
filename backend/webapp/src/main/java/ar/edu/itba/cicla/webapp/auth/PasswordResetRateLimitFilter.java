package ar.edu.itba.cicla.webapp.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletRequest;
import java.time.Clock;
import java.util.Set;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class PasswordResetRateLimitFilter extends AuthRateLimitFilter {
    private static final Set<String> PATHS = Set.of("/api/auth/forgot-password", "/api/auth/reset-password",
            "/reset-password", "/reset-password/request");

    public PasswordResetRateLimitFilter(ObjectMapper json, Clock clock,
            @Value("${cicla.password-reset.per-ip-limit:10}") int perIpLimit,
            @Value("${cicla.password-reset.global-limit:100}") int globalLimit) {
        super(json, clock, perIpLimit, globalLimit);
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !"POST".equals(request.getMethod()) || !PATHS.contains(request.getServletPath());
    }
}
