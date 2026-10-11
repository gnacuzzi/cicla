package ar.edu.itba.cicla.webapp.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletRequest;
import java.time.Clock;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

@Component
public class LoginRateLimitFilter extends AuthRateLimitFilter {
    public LoginRateLimitFilter(ObjectMapper json, Clock clock,
            @Value("${cicla.login.per-ip-limit:10}") int perIpLimit,
            @Value("${cicla.login.global-limit:100}") int globalLimit) {
        super(json, clock, perIpLimit, globalLimit);
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !"POST".equals(request.getMethod()) || !"/api/auth/login".equals(request.getServletPath());
    }

}
