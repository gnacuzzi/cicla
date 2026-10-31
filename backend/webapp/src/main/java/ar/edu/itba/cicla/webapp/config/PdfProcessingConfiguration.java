package ar.edu.itba.cicla.webapp.config;

import ar.edu.itba.cicla.model.analysis.PdfProcessingCapacity;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import java.time.Duration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;

@Configuration(proxyBeanMethods = false)
public class PdfProcessingConfiguration {
    @Bean
    public PdfProcessingLimits pdfProcessingLimits(Environment environment) {
        var defaults = PdfProcessingLimits.DEFAULT;
        return new PdfProcessingLimits(
                environment.getProperty("cicla.pdf.max-pages", Integer.class, defaults.maxPages()),
                environment.getProperty("cicla.pdf.max-characters", Integer.class, defaults.maxCharacters()),
                environment.getProperty("cicla.pdf.max-fragments", Integer.class, defaults.maxFragments()),
                environment.getProperty("cicla.pdf.max-cells", Integer.class, defaults.maxCells()),
                environment.getProperty("cicla.pdf.max-rows", Integer.class, defaults.maxRows()),
                environment.getProperty("cicla.pdf.max-results", Integer.class, defaults.maxResults()));
    }
    @Bean
    public PdfProcessingCapacity pdfProcessingCapacity(Environment environment) {
        var defaults = PdfProcessingCapacity.DEFAULT;
        return new PdfProcessingCapacity(
                environment.getProperty("cicla.pdf.workers", Integer.class, defaults.workers()),
                environment.getProperty("cicla.pdf.queue", Integer.class, defaults.queue()),
                Duration.ofMillis(environment.getProperty("cicla.pdf.timeout-ms", Long.class, defaults.timeout().toMillis())),
                environment.getProperty("cicla.pdf.worker-heap-mib", Integer.class, defaults.workerHeapMiB()));
    }
}
