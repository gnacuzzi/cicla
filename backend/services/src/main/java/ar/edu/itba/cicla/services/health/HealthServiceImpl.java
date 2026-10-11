package ar.edu.itba.cicla.services.health;


import ar.edu.itba.cicla.interfaces.health.HealthDao;
import ar.edu.itba.cicla.interfaces.health.HealthService;
import ar.edu.itba.cicla.model.health.HealthReport;
import org.springframework.stereotype.Service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@Service
public class HealthServiceImpl implements HealthService {

    private static final Logger LOGGER = LoggerFactory.getLogger(HealthServiceImpl.class);

    private final HealthDao dao;

    public HealthServiceImpl(HealthDao dao) {
        this.dao = dao;
    }

    public HealthReport check() {
        try {
            return dao.isAvailable() ? HealthReport.up() : HealthReport.databaseDown();
        } catch (RuntimeException exception) {
            Throwable rootCause = rootCause(exception);
            LOGGER.warn("Database health check failed: {}", rootCause.getMessage());
            return HealthReport.databaseDown();
        }
    }

    private Throwable rootCause(Throwable throwable) {
        Throwable current = throwable;
        while (current.getCause() != null && current.getCause() != current) {
            current = current.getCause();
        }
        return current;
    }
}
