package ar.edu.itba.cicla.webapp.config;

import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.PdfProcessingCapacity;
import java.time.Duration;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import static org.junit.jupiter.api.Assertions.*;

class PdfProcessingConfigurationTest {
    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withUserConfiguration(PdfProcessingConfiguration.class);

    @Test void defaultsAndOverridesAreWiredAndValidatedAtStartup() {
        runner.run(context -> assertEquals(PdfProcessingLimits.DEFAULT, context.getBean(PdfProcessingLimits.class)));
        runner.withPropertyValues("cicla.pdf.max-pages=2", "cicla.pdf.max-characters=3",
                "cicla.pdf.max-fragments=4", "cicla.pdf.max-cells=5", "cicla.pdf.max-rows=6",
                "cicla.pdf.max-results=7").run(context -> assertEquals(new PdfProcessingLimits(2, 3, 4, 5, 6, 7),
                context.getBean(PdfProcessingLimits.class)));
    }

    @ParameterizedTest
    @ValueSource(strings = {"max-pages", "max-characters", "max-fragments", "max-cells", "max-rows", "max-results"})
    void invalidConfigurationFailsStartup(String field) {
        runner.withPropertyValues("cicla.pdf." + field + "=0")
                .run(context -> assertNotNull(context.getStartupFailure()));
    }

    @Test void nonNumericConfigurationFailsStartup() {
        runner.withPropertyValues("cicla.pdf.max-pages=invalid")
                .run(context -> assertNotNull(context.getStartupFailure()));
    }
    @Test void capacityDefaultsAndOverridesUseTheValidatedModelPolicy() {
        runner.run(context -> assertEquals(PdfProcessingCapacity.DEFAULT, context.getBean(PdfProcessingCapacity.class)));
        runner.withPropertyValues("cicla.pdf.workers=1", "cicla.pdf.queue=0",
                "cicla.pdf.timeout-ms=2500", "cicla.pdf.worker-heap-mib=128")
                .run(context -> assertEquals(new PdfProcessingCapacity(1, 0, Duration.ofMillis(2500), 128),
                        context.getBean(PdfProcessingCapacity.class)));
    }

    @ParameterizedTest
    @ValueSource(strings = {"workers=0", "workers=17", "queue=-1", "queue=65",
            "timeout-ms=0", "timeout-ms=60001", "worker-heap-mib=63", "worker-heap-mib=1025"})
    void invalidCapacityFailsStartup(String property) {
        runner.withPropertyValues("cicla.pdf." + property).run(context -> assertNotNull(context.getStartupFailure()));
    }
}
