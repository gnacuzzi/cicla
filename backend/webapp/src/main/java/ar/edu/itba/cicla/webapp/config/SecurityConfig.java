package ar.edu.itba.cicla.webapp.config;

import ar.edu.itba.cicla.interfaces.auth.LoginService;
import ar.edu.itba.cicla.webapp.auth.LoginRateLimitFilter;
import ar.edu.itba.cicla.webapp.auth.PasswordResetRateLimitFilter;
import ar.edu.itba.cicla.webapp.auth.RegistrationRateLimitFilter;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import ar.edu.itba.cicla.webapp.error.ApiError;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.DispatcherType;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.List;
import java.util.Map;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

@Configuration
public class SecurityConfig {
    @Bean
    SecurityFilterChain security(HttpSecurity http, LoginService login, ObjectMapper json, LoginRateLimitFilter loginLimiter,
            RegistrationRateLimitFilter registrationLimiter, PasswordResetRateLimitFilter passwordResetLimiter) throws Exception {
        // Credentials are explicit Bearer headers, never browser-managed cookies.
        http.csrf(csrf -> csrf.disable())
            .cors(cors -> cors.configurationSource(corsSource()))
            .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .requestCache(cache -> cache.disable())
            .authorizeHttpRequests(auth -> auth
                // Preserve the original HTTP error instead of turning /error dispatches into a false 401.
                .dispatcherTypeMatchers(DispatcherType.ERROR).permitAll()
                .requestMatchers(HttpMethod.GET, "/api/health", "/verify-email", "/reset-password", "/api/auth/reset-password").permitAll()
                .requestMatchers(HttpMethod.POST, "/api/auth/login", "/api/auth/register", "/api/auth/resend-verification",
                    "/verify-email", "/verify-email/resend", "/api/auth/forgot-password", "/api/auth/reset-password",
                    "/reset-password", "/reset-password/request").permitAll()
                .anyRequest().authenticated())
            .exceptionHandling(errors -> errors
                .authenticationEntryPoint((request, response, exception) -> error(response, json, 401, "SESSION_EXPIRED",
                        "Tu sesión venció. Volvé a iniciar sesión.", true))
                .accessDeniedHandler((request, response, exception) -> error(response, json, 403, "ACCESS_DENIED",
                        "No tenés permiso para acceder a esta información.", false)))
            .addFilterBefore(loginLimiter, UsernamePasswordAuthenticationFilter.class)
            .addFilterBefore(registrationLimiter, UsernamePasswordAuthenticationFilter.class)
            .addFilterBefore(passwordResetLimiter, UsernamePasswordAuthenticationFilter.class)
            .addFilterBefore(new OncePerRequestFilter() {
                @Override protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                        FilterChain chain) throws ServletException, IOException {
                    response.setHeader("Cache-Control", "no-store");
                    String header = request.getHeader("Authorization");
                    if (header != null && header.startsWith("Bearer ")) {
                        login.authenticate(header.substring(7)).ifPresent(identity -> {
                            var context = SecurityContextHolder.createEmptyContext();
                            context.setAuthentication(UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of()));
                            SecurityContextHolder.setContext(context);
                        });
                    }
                    chain.doFilter(request, response);
                }
            }, UsernamePasswordAuthenticationFilter.class);
        return http.build();
    }

    // Run limiters inside the security chain, after CORS, including rejected requests.
    @Bean FilterRegistrationBean<LoginRateLimitFilter> loginFilterRegistration(LoginRateLimitFilter filter) {
        var registration = new FilterRegistrationBean<>(filter); registration.setEnabled(false); return registration;
    }
    @Bean FilterRegistrationBean<RegistrationRateLimitFilter> registrationFilterRegistration(RegistrationRateLimitFilter filter) {
        var registration = new FilterRegistrationBean<>(filter); registration.setEnabled(false); return registration;
    }
    @Bean FilterRegistrationBean<PasswordResetRateLimitFilter> passwordResetFilterRegistration(PasswordResetRateLimitFilter filter) {
        var registration = new FilterRegistrationBean<>(filter); registration.setEnabled(false); return registration;
    }

    private UrlBasedCorsConfigurationSource corsSource() {
        var config = new CorsConfiguration();
        config.setAllowedOriginPatterns(List.of("http://localhost:*", "http://127.0.0.1:*"));
        config.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        config.setAllowedHeaders(List.of("Content-Type", "Authorization", "Idempotency-Key"));
        config.setExposedHeaders(List.of("Retry-After", "WWW-Authenticate"));
        var source = new UrlBasedCorsConfigurationSource(); source.registerCorsConfiguration("/api/**", config);
        return source;
    }

    private static void error(HttpServletResponse response, ObjectMapper json, int status, String code, String message,
                              boolean bearerChallenge)
            throws IOException {
        response.setStatus(status); response.setContentType("application/json"); response.setCharacterEncoding("UTF-8");
        response.setHeader("Cache-Control", "no-store");
        if (bearerChallenge) response.setHeader("WWW-Authenticate", "Bearer");
        json.writeValue(response.getWriter(), new ApiError(code, message, Map.of()));
    }
}
