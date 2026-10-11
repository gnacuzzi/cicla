package ar.edu.itba.cicla.webapp.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletRequest;
import java.time.Clock;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class RegistrationRateLimitFilter extends AuthRateLimitFilter {
    public RegistrationRateLimitFilter(ObjectMapper json, Clock clock,
            @Value("${cicla.registration.per-ip-limit:5}") int perIpLimit,
            @Value("${cicla.registration.global-limit:100}") int globalLimit) {
        super(json, clock, perIpLimit, globalLimit);
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !"POST".equals(request.getMethod())
                || !("/api/auth/register".equals(request.getServletPath())
                || "/api/auth/resend-verification".equals(request.getServletPath())
                || "/verify-email/resend".equals(request.getServletPath()));
    }

}
