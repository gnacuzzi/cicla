package ar.edu.itba.cicla.webapp.auth;

import ar.edu.itba.cicla.interfaces.auth.SessionDao;
import java.time.Clock;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
@ConditionalOnProperty(
        prefix = "cicla.session.purge",
        name = "enabled",
        havingValue = "true",
        matchIfMissing = true)
public class ExpiredSessionPurgeJob {
    private static final Logger LOGGER = LoggerFactory.getLogger(ExpiredSessionPurgeJob.class);

    private final SessionDao sessions;
    private final Clock clock;
    private final int batchSize;
    private final int maxBatches;

    public ExpiredSessionPurgeJob(
            SessionDao sessions,
            Clock clock,
            @Value("${cicla.session.purge.batch-size:500}") int batchSize,
            @Value("${cicla.session.purge.max-batches:10}") int maxBatches) {
        if (batchSize <= 0) throw new IllegalArgumentException("batchSize must be positive");
        if (maxBatches <= 0) throw new IllegalArgumentException("maxBatches must be positive");
        this.sessions = sessions;
        this.clock = clock;
        this.batchSize = batchSize;
        this.maxBatches = maxBatches;
    }

    @Scheduled(
            initialDelayString = "${cicla.session.purge.initial-delay:PT5M}",
            fixedDelayString = "${cicla.session.purge.fixed-delay:P1D}")
    public void run() {
        try {
            int deleted = purgeExpiredSessions(clock.instant());
            if (deleted > 0) LOGGER.info("Expired session purge deleted {} rows", deleted);
        } catch (RuntimeException exception) {
            LOGGER.error("Expired session purge failed", exception);
        }
    }

    int purgeExpiredSessions(Instant cutoff) {
        int total = 0;
        for (int batch = 0; batch < maxBatches; batch++) {
            int deleted = sessions.deleteExpiredBefore(cutoff, batchSize);
            total += deleted;
            if (deleted < batchSize) break;
        }
        return total;
    }
}
