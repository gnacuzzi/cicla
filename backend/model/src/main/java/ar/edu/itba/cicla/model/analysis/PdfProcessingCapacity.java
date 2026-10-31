package ar.edu.itba.cicla.model.analysis;

import java.time.Duration;

/** Capacidad por instancia de backend; el plazo incluye espera en cola e inicio del proceso. */
public record PdfProcessingCapacity(int workers, int queue, Duration timeout, int workerHeapMiB) {
    public static final PdfProcessingCapacity DEFAULT = new PdfProcessingCapacity(2, 2, Duration.ofSeconds(15), 256);

    public PdfProcessingCapacity {
        if (workers < 1 || workers > 16 || queue < 0 || queue > 64
                || timeout == null || timeout.isNegative() || timeout.isZero()
                || timeout.compareTo(Duration.ofMinutes(1)) > 0
                || workerHeapMiB < 64 || workerHeapMiB > 1024) {
            throw new IllegalArgumentException("Invalid PDF processing capacity");
        }
    }
}
