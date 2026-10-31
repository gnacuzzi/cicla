package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.*;
import ar.edu.itba.cicla.model.analysis.exception.*;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import java.io.*;
import java.nio.file.Path;
import java.time.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.junit.jupiter.params.provider.MethodSource;
import org.springframework.context.support.GenericApplicationContext;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import static ar.edu.itba.cicla.model.analysis.exception.PdfProcessingException.Reason.*;
import static org.junit.jupiter.api.Assertions.*;

class IsolatedPdfDocumentProcessorTest {
    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-10-30T12:00:00Z"), ZoneOffset.UTC);
    private static final PdfProcessingLimits LIMITS = PdfProcessingLimits.DEFAULT;
    private static NewAnalysisDocument document() {
        return new NewAnalysisDocument("synthetic.pdf", "application/pdf", TestPdfs.onePage());
    }
    private static PdfProcessingCapacity capacity(int queue, long milliseconds) {
        return new PdfProcessingCapacity(1, queue, Duration.ofMillis(milliseconds), 128);
    }
    private static Process child(Class<?> main) throws IOException {
        return new ProcessBuilder(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                "-Xmx128m", "-cp", System.getProperty("java.class.path"), main.getName())
                .redirectError(ProcessBuilder.Redirect.DISCARD).start();
    }
    private static PdfProcessingException rejected(Runnable action) {
        return assertThrows(PdfProcessingException.class, action::run);
    }

    @Test void realWorkerPreservesCompleteExtractionAndReleasesAfterSuccessAndDocumentRejection() {
        var fixture = LabReportFixtures.THYROID_PANEL;
        var pdf = new NewAnalysisDocument(fixture.fileName(), "application/pdf", fixture.content());
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(0, 10000), CLOCK)) {
            assertEquals(new PdfLabReportExtractor(CLOCK, LIMITS).extract(pdf.content()), processor.process(pdf, true));
            var protectedPdf = new NewAnalysisDocument("protected.pdf", "application/pdf", TestPdfs.requiringPassword());
            assertEquals(DocumentRejectionReason.PASSWORD_PROTECTED_PDF,
                    assertThrows(InvalidAnalysisDocumentException.class, () -> processor.process(protectedPdf, true)).reason());
            assertNotNull(processor.process(document(), false));
        }
    }

    @ParameterizedTest @ValueSource(booleans = {false, true})
    void timeoutKillsANonCooperativeProcessBeforeTheNextRequestUsesCapacity(boolean consumeCpu) throws Exception {
        var blocked = new AtomicBoolean(true);
        var children = new CopyOnWriteArrayList<Process>();
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(0, 2000), CLOCK, System::nanoTime, () -> {
            var child = child(blocked.get() ? (consumeCpu ? BusyWorker.class : BlockingWorker.class) : PdfProcessingWorker.class);
            children.add(child); return child;
        })) {
            assertEquals(PDF_PROCESSING_TIMEOUT, rejected(() -> processor.process(document(), true)).reason());
            assertEquals(1, children.size());
            assertFalse(children.getFirst().isAlive());
            blocked.set(false);
            assertNotNull(processor.process(document(), true));
            assertTrue(children.stream().noneMatch(Process::isAlive));
        }
    }

    @Test void boundedQueueRejectsExcessAndQueuedDeadlineDoesNotGetANewBudget() throws Exception {
        var children = new CopyOnWriteArrayList<Process>();
        var launched = new CountDownLatch(1);
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(1, 2000), CLOCK, System::nanoTime, () -> {
            var child = child(BlockingWorker.class); children.add(child); launched.countDown(); return child;
        }); var requests = Executors.newFixedThreadPool(3)) {
            var first = requests.submit(() -> rejected(() -> processor.process(document(), true)).reason());
            assertTrue(launched.await(5, TimeUnit.SECONDS));
            var start = new CyclicBarrier(2);
            Callable<PdfProcessingException.Reason> request = () -> {
                start.await(); return rejected(() -> processor.process(document(), true)).reason();
            };
            long queuedAt = System.nanoTime();
            var second = requests.submit(request);
            var third = requests.submit(request);
            assertEquals(PDF_PROCESSING_TIMEOUT, first.get(5, TimeUnit.SECONDS));
            var outcomes = List.of(second.get(5, TimeUnit.SECONDS), third.get(5, TimeUnit.SECONDS));
            assertTrue(outcomes.contains(PDF_PROCESSING_BUSY));
            assertTrue(outcomes.contains(PDF_PROCESSING_TIMEOUT));
            assertTrue(System.nanoTime() - queuedAt < Duration.ofMillis(3500).toNanos(), "Queue wait consumes the same deadline");
            assertTrue(children.stream().noneMatch(Process::isAlive));
        }
    }

    static List<LabReportFixtures.LabReportFixture> reports() { return LabReportFixtures.all(); }

    @ParameterizedTest @MethodSource("reports")
    void isolatedProtocolPreservesEveryFieldOfExistingSyntheticReports(LabReportFixtures.LabReportFixture fixture) {
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(1, 10000), CLOCK)) {
            var pdf = new NewAnalysisDocument(fixture.fileName(), "application/pdf", fixture.content());
            assertEquals(new PdfLabReportExtractor(CLOCK, LIMITS).extract(pdf.content()), processor.process(pdf, true));
        }
    }

    @Test void deadlineAlsoTerminatesAProcessThatNeverReadsItsInput() {
        var children = new CopyOnWriteArrayList<Process>();
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(1, 2000), CLOCK, System::nanoTime, () -> {
            var child = child(NeverReadingWorker.class); children.add(child); return child;
        })) {
            byte[] bytes = new byte[2 * 1024 * 1024];
            var document = new NewAnalysisDocument("synthetic.pdf", "application/pdf", bytes);
            assertEquals(PDF_PROCESSING_TIMEOUT, rejected(() -> processor.process(document, true)).reason());
            assertTrue(children.stream().noneMatch(Process::isAlive));
        }
    }

    @Test void timeoutCauseIsPublishedBeforeKillingTheProcessClosesItsPipes() throws Exception {
        var now = new AtomicLong();
        var caller = new AtomicReference<Thread>();
        var callerReads = new AtomicInteger();
        var waitBudgetRead = new CountDownLatch(1);
        var child = new CancellationRaceProcess();
        java.util.function.LongSupplier ticker = () -> {
            long value = now.get();
            if (Thread.currentThread() == caller.get() && callerReads.incrementAndGet() == 2) {
                waitBudgetRead.countDown();
            }
            return value;
        };
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(1, 5000), CLOCK, ticker, () -> child);
             var requests = Executors.newSingleThreadExecutor()) {
            var response = requests.submit(() -> {
                caller.set(Thread.currentThread());
                return rejected(() -> processor.process(document(), true)).reason();
            });
            assertTrue(waitBudgetRead.await(5, TimeUnit.SECONDS));
            assertTrue(child.readStarted.await(5, TimeUnit.SECONDS));
            now.set(Duration.ofSeconds(5).toNanos());

            assertEquals(PDF_PROCESSING_TIMEOUT, response.get(5, TimeUnit.SECONDS));
            assertFalse(child.isAlive());
        }
    }

    @Test void workerCrashReleasesCapacityAndNeverBecomesAFailedAnalysis() {
        var crash = new AtomicBoolean(true);
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(0, 5000), CLOCK, System::nanoTime,
                () -> child(crash.get() ? CrashingWorker.class : PdfProcessingWorker.class))) {
            assertEquals(PDF_PROCESSING_UNAVAILABLE, rejected(() -> processor.process(document(), true)).reason());
            crash.set(false);
            assertNotNull(processor.process(document(), true));
        }
    }

    @Test void monotonicDeadlineIncludesStartupWithoutChangingTheClinicalClock() {
        var ticker = new AtomicLong();
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(0, 5000), CLOCK, ticker::get, () -> {
            ticker.set(Duration.ofSeconds(6).toNanos());
            return child(PdfProcessingWorker.class);
        })) {
            assertEquals(PDF_PROCESSING_TIMEOUT, rejected(() -> processor.process(document(), true)).reason());
            assertEquals(Instant.parse("2026-10-30T12:00:00Z"), CLOCK.instant());
        }
    }

    @Test void shutdownKillsRunningWorkRejectsQueuedAndFutureRequests() throws Exception {
        var launched = new CountDownLatch(1);
        var children = new CopyOnWriteArrayList<Process>();
        var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(1, 10000), CLOCK, System::nanoTime, () -> {
            var child = child(BlockingWorker.class);
            children.add(child);
            launched.countDown();
            return child;
        });
        try (processor; var context = new GenericApplicationContext(); var requests = Executors.newFixedThreadPool(3)) {
            context.registerBean(IsolatedPdfDocumentProcessor.class, () -> processor);
            context.refresh();
            var first = requests.submit(() -> rejected(() -> processor.process(document(), true)).reason());
            assertTrue(launched.await(5, TimeUnit.SECONDS));
            var contenders = new ExecutorCompletionService<PdfProcessingException.Reason>(requests);
            var start = new CyclicBarrier(2);
            Callable<PdfProcessingException.Reason> contend = () -> {
                start.await();
                return rejected(() -> processor.process(document(), true)).reason();
            };
            contenders.submit(contend);
            contenders.submit(contend);
            var excess = contenders.poll(5, TimeUnit.SECONDS);
            assertNotNull(excess);
            // BUSY demuestra que el otro contendiente ya ocupó la única posición en cola.
            assertEquals(PDF_PROCESSING_BUSY, excess.get());

            context.close();

            assertEquals(PDF_PROCESSING_UNAVAILABLE, first.get(5, TimeUnit.SECONDS));
            var queued = contenders.poll(5, TimeUnit.SECONDS);
            assertNotNull(queued);
            assertEquals(PDF_PROCESSING_UNAVAILABLE, queued.get());
            assertEquals(1, children.size(), "Queued work must not start during shutdown");
            assertTrue(children.stream().noneMatch(Process::isAlive));
            assertEquals(PDF_PROCESSING_UNAVAILABLE, rejected(() -> processor.process(document(), true)).reason());
        }
    }

    @Test @ExtendWith(OutputCaptureExtension.class)
    void startupDiagnosticDoesNotLogExceptionMessagesOrDocumentData(CapturedOutput output) {
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(1, 1000), CLOCK, System::nanoTime,
                () -> { throw new IOException("synthetic-sensitive-marker"); })) {
            assertEquals(PDF_PROCESSING_UNAVAILABLE, rejected(() -> processor.process(document(), true)).reason());
        }
        assertTrue(output.getAll().contains("stage=startup"));
        assertTrue(output.getAll().contains("type=java.io.IOException"));
        assertFalse(output.getAll().contains("synthetic-sensitive-marker"));
        assertFalse(output.getAll().contains("synthetic.pdf"));
    }

    @Test void twoWorkersAllowOnlyTwoLiveProcessesAndZeroWaitingJobs() throws Exception {
        var launched = new CountDownLatch(2);
        var children = new CopyOnWriteArrayList<Process>();
        var capacity = new PdfProcessingCapacity(2, 0, Duration.ofSeconds(10), 128);
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity, CLOCK, System::nanoTime, () -> {
            var child = child(BlockingWorker.class); children.add(child); launched.countDown(); return child;
        }); var requests = Executors.newFixedThreadPool(2)) {
            var first = requests.submit(() -> rejected(() -> processor.process(document(), true)).reason());
            var second = requests.submit(() -> rejected(() -> processor.process(document(), true)).reason());
            assertTrue(launched.await(5, TimeUnit.SECONDS));
            assertEquals(2, children.stream().filter(Process::isAlive).count());
            assertEquals(PDF_PROCESSING_BUSY, rejected(() -> processor.process(document(), true)).reason());
            processor.close();
            assertEquals(PDF_PROCESSING_UNAVAILABLE, first.get(5, TimeUnit.SECONDS));
            assertEquals(PDF_PROCESSING_UNAVAILABLE, second.get(5, TimeUnit.SECONDS));
            assertTrue(children.stream().noneMatch(Process::isAlive));
        }
    }

    @Test void processingCannotWaitInsideAnExistingTransaction() {
        try (var processor = new IsolatedPdfDocumentProcessor(LIMITS, capacity(0, 1000), CLOCK)) {
            TransactionSynchronizationManager.setActualTransactionActive(true);
            try { assertThrows(IllegalStateException.class, () -> processor.process(document(), false)); }
            finally { TransactionSynchronizationManager.clear(); }
        }
    }

    /** Fuerza EOF y su manejo antes de que la primera llamada a kill regrese. */
    private static class CancellationRaceProcess extends Process {
        final CountDownLatch readStarted = new CountDownLatch(1);
        final CountDownLatch killed = new CountDownLatch(1);
        final CountDownLatch cleanupStarted = new CountDownLatch(1);
        final AtomicInteger kills = new AtomicInteger();

        @Override public OutputStream getOutputStream() { return OutputStream.nullOutputStream(); }
        @Override public InputStream getErrorStream() { return InputStream.nullInputStream(); }
        @Override public InputStream getInputStream() {
            return new InputStream() {
                @Override public int read() throws IOException {
                    readStarted.countDown();
                    try {
                        if (!killed.await(5, TimeUnit.SECONDS)) throw new IOException("Synthetic read timed out");
                    } catch (InterruptedException interrupted) {
                        Thread.currentThread().interrupt();
                        throw new IOException("Synthetic read interrupted");
                    }
                    return -1;
                }
            };
        }
        @Override public Process destroyForcibly() {
            if (kills.incrementAndGet() == 1) {
                killed.countDown();
                try {
                    if (!cleanupStarted.await(5, TimeUnit.SECONDS)) throw new IllegalStateException("Synthetic cleanup timed out");
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    throw new IllegalStateException("Synthetic kill interrupted");
                }
            } else {
                cleanupStarted.countDown();
            }
            return this;
        }
        @Override public void destroy() { destroyForcibly(); }
        @Override public boolean isAlive() { return killed.getCount() != 0; }
        @Override public int exitValue() {
            if (isAlive()) throw new IllegalThreadStateException();
            return 0;
        }
        @Override public int waitFor() throws InterruptedException { killed.await(); return 0; }
    }

    /** Simula una biblioteca que ignora interrupciones y no produce respuesta. Solo datos sintéticos. */
    public static class BlockingWorker {
        public static void main(String[] args) throws Exception {
            PdfWorkerProtocol.readRequest(new DataInputStream(System.in));
            while (true) { try { Thread.sleep(100); } catch (InterruptedException ignored) { } }
        }
    }
    public static class BusyWorker {
        public static void main(String[] args) throws Exception {
            PdfWorkerProtocol.readRequest(new DataInputStream(System.in));
            while (true) Thread.onSpinWait();
        }
    }
    public static class NeverReadingWorker {
        public static void main(String[] args) throws Exception { while (true) Thread.sleep(100); }
    }
    public static class CrashingWorker {
        public static void main(String[] args) { System.exit(2); }
    }
}
