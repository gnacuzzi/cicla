package ar.edu.itba.cicla.webapp.config;

import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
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
}
