package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.PdfDocumentProcessor;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.PdfProcessingCapacity;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.exception.DocumentRejectionReason;
import ar.edu.itba.cicla.model.analysis.exception.InvalidAnalysisDocumentException;
import ar.edu.itba.cicla.model.analysis.exception.PdfProcessingException;
import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.IOException;
import java.nio.file.Path;
import java.time.Clock;
import java.util.HashMap;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.SynchronousQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.locks.LockSupport;
import java.util.function.LongSupplier;
import java.util.jar.JarFile;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import static ar.edu.itba.cicla.model.analysis.exception.PdfProcessingException.Reason.*;

/** Cola acotada; cada trabajador espera la muerte efectiva de su JVM antes de tomar otro PDF. */
@Service
public final class IsolatedPdfDocumentProcessor implements PdfDocumentProcessor, AutoCloseable, DisposableBean {
    private static final Logger LOGGER = LoggerFactory.getLogger(IsolatedPdfDocumentProcessor.class);

    @FunctionalInterface interface Launcher { Process start() throws IOException; }
    private final PdfProcessingLimits limits;
    private final PdfProcessingCapacity capacity;
    private final Clock clock;
    private final LongSupplier nanoTime;
    private final Launcher launcher;
    private final ThreadPoolExecutor executor;
    private final Thread supervisor;
    private final Set<Job> jobs = ConcurrentHashMap.newKeySet();
    private final AtomicBoolean closed = new AtomicBoolean();

    @Autowired
    public IsolatedPdfDocumentProcessor(PdfProcessingLimits limits, PdfProcessingCapacity capacity, Clock clock) {
        this(limits, capacity, clock, System::nanoTime, () -> startJvm(capacity));
    }

    IsolatedPdfDocumentProcessor(PdfProcessingLimits limits, PdfProcessingCapacity capacity, Clock clock,
                                 LongSupplier nanoTime, Launcher launcher) {
        this.limits = limits;
        this.capacity = capacity;
        this.clock = clock;
        this.nanoTime = nanoTime;
        this.launcher = launcher;
        BlockingQueue<Runnable> queue = capacity.queue() == 0 ? new SynchronousQueue<>()
                : new ArrayBlockingQueue<>(capacity.queue());
        executor = new ThreadPoolExecutor(capacity.workers(), capacity.workers(), 0, TimeUnit.MILLISECONDS,
                queue, task -> {
                    var thread = new Thread(task, "cicla-pdf-worker");
                    thread.setDaemon(true);
                    return thread;
                }, new ThreadPoolExecutor.AbortPolicy());
        supervisor = new Thread(() -> {
            while (!closed.get()) {
                jobs.forEach(job -> {
                    if (job.remaining() <= 0) job.stop(PDF_PROCESSING_TIMEOUT);
                });
                LockSupport.parkNanos(TimeUnit.MILLISECONDS.toNanos(10));
            }
        }, "cicla-pdf-deadlines");
        supervisor.setDaemon(true);
        supervisor.start();
    }

    @Override
    public ExtractedAnalysis process(NewAnalysisDocument document, boolean extract) {
        if (TransactionSynchronizationManager.isActualTransactionActive()) {
            throw new IllegalStateException("PDF processing must run outside a transaction");
        }
        if (closed.get()) throw new PdfProcessingException(PDF_PROCESSING_UNAVAILABLE);
        var job = new Job(document, extract);
        jobs.add(job);
        try {
            executor.execute(job);
        } catch (RejectedExecutionException full) {
            jobs.remove(job);
            throw new PdfProcessingException(closed.get() ? PDF_PROCESSING_UNAVAILABLE : PDF_PROCESSING_BUSY);
        }
        try {
            long remaining = job.remaining();
            if (remaining <= 0) throw new TimeoutException();
            return job.result.get(remaining, TimeUnit.NANOSECONDS);
        } catch (TimeoutException expired) {
            job.stop(PDF_PROCESSING_TIMEOUT);
            throw new PdfProcessingException(PDF_PROCESSING_TIMEOUT);
        } catch (InterruptedException interrupted) {
            job.stop(PDF_PROCESSING_UNAVAILABLE);
            Thread.currentThread().interrupt();
            throw new PdfProcessingException(PDF_PROCESSING_UNAVAILABLE);
        } catch (ExecutionException failure) {
            if (failure.getCause() instanceof RuntimeException exception) throw exception;
            throw new PdfProcessingException(PDF_PROCESSING_UNAVAILABLE);
        } finally {
            // Normalmente tarda milisegundos; no bloquea indefinidamente al request si el OS demora el kill.
            try { job.finished.await(2, TimeUnit.SECONDS); }
            catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); }
        }
    }

    private final class Job implements Runnable {
        private final NewAnalysisDocument document;
        private final boolean extract;
        private final long submitted = nanoTime.getAsLong();
        private final CompletableFuture<ExtractedAnalysis> result = new CompletableFuture<>();
        private final CountDownLatch finished = new CountDownLatch(1);
        private Process process;
        private boolean cancelled;

        Job(NewAnalysisDocument document, boolean extract) { this.document = document; this.extract = extract; }
        long remaining() { return capacity.timeout().toNanos() - (nanoTime.getAsLong() - submitted); }

        synchronized void stop(PdfProcessingException.Reason reason) {
            cancelled = true;
            // Fija la causa antes de que terminar el proceso cierre sus pipes y produzca EOF.
            result.completeExceptionally(new PdfProcessingException(reason));
            if (process != null) process.destroyForcibly();
            if (executor.remove(this)) markFinished();
        }

        // Solo después de retirar el trabajo de la cola o confirmar la salida de su proceso.
        private void markFinished() {
            jobs.remove(this);
            finished.countDown();
        }

        @Override public void run() {
            Process child = null;
            String stage = "startup";
            try {
                synchronized (this) { if (cancelled) return; }
                if (remaining() <= 0) throw new PdfProcessingException(PDF_PROCESSING_TIMEOUT);
                child = launcher.start();
                synchronized (this) {
                    process = child;
                    if (cancelled || closed.get()) {
                        child.destroyForcibly();
                        throw new PdfProcessingException(PDF_PROCESSING_UNAVAILABLE);
                    }
                }
                if (remaining() <= 0) throw new PdfProcessingException(PDF_PROCESSING_TIMEOUT);
                try (var output = new DataOutputStream(new BufferedOutputStream(child.getOutputStream()));
                     var input = new DataInputStream(new BufferedInputStream(child.getInputStream()))) {
                    stage = "request";
                    PdfWorkerProtocol.writeRequest(output, document, extract, limits, clock);
                    stage = "response";
                    int status = input.readUnsignedByte();
                    if (status == 1) throw new InvalidAnalysisDocumentException(
                            DocumentRejectionReason.valueOf(input.readUTF()), input.readUTF());
                    if (status != 0) throw new IOException("Invalid PDF worker response");
                    var value = PdfWorkerProtocol.readResult(input, limits);
                    stage = "exit";
                    if (child.waitFor() != 0) throw new IOException("PDF worker exited unsuccessfully");
                    if (remaining() <= 0) throw new PdfProcessingException(PDF_PROCESSING_TIMEOUT);
                    result.complete(value);
                }
            } catch (InvalidAnalysisDocumentException | PdfProcessingException expected) {
                result.completeExceptionally(expected);
            } catch (Exception failure) {
                if (result.completeExceptionally(new PdfProcessingException(PDF_PROCESSING_UNAVAILABLE))) {
                    Integer exitCode = child != null && !child.isAlive() ? child.exitValue() : null;
                    LOGGER.warn("PDF processing unavailable: stage={}, type={}, exitCode={}",
                            stage, failure.getClass().getName(), exitCode);
                }
            } finally {
                if (child != null) {
                    // Un slot nunca se libera porque un Future se canceló: exige que el proceso haya terminado.
                    child.destroyForcibly();
                    boolean dead = false;
                    while (!dead) {
                        try { dead = child.waitFor(100, TimeUnit.MILLISECONDS); }
                        catch (InterruptedException interrupted) { child.destroyForcibly(); }
                    }
                }
                markFinished();
            }
        }
    }

    @Override public void destroy() { close(); }

    @Override public void close() {
        if (!closed.compareAndSet(false, true)) return;
        supervisor.interrupt();
        jobs.forEach(job -> job.stop(PDF_PROCESSING_UNAVAILABLE));
        for (Runnable pending : executor.shutdownNow()) {
            var job = (Job) pending;
            job.stop(PDF_PROCESSING_UNAVAILABLE);
            job.markFinished();
        }
        try {
            supervisor.join(2000);
            executor.awaitTermination(2, TimeUnit.SECONDS);
        } catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); }
    }

    private static Process startJvm(PdfProcessingCapacity capacity) throws IOException {
        String classpath = System.getProperty("java.class.path");
        String main = PdfProcessingWorker.class.getName();
        // java -jar usa clases/dependencias anidadas; PropertiesLauncher las resuelve sin arrancar Spring.
        if (!classpath.contains(File.pathSeparator) && classpath.endsWith(".jar")) {
            try (var jar = new JarFile(classpath)) {
                String entry = jar.getManifest().getMainAttributes().getValue("Main-Class");
                if (entry != null && entry.startsWith("org.springframework.boot.loader.")) {
                    main = "org.springframework.boot.loader.launch.PropertiesLauncher";
                }
            }
        }
        var builder = new ProcessBuilder(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                "-Xmx" + capacity.workerHeapMiB() + "m", "-XX:ActiveProcessorCount=1",
                "-XX:+ExitOnOutOfMemoryError", "-Djava.awt.headless=true",
                "-Dloader.main=" + PdfProcessingWorker.class.getName(), "-cp", classpath, main);
        // La JVM hija recibe solo el entorno mínimo del OS, nunca configuración SMTP/DB o credenciales.
        var inherited = new HashMap<>(builder.environment());
        builder.environment().clear();
        for (String key : List.of("SystemRoot", "WINDIR", "TMPDIR", "TEMP", "LANG")) {
            if (inherited.containsKey(key)) builder.environment().put(key, inherited.get(key));
        }
        return builder.redirectError(ProcessBuilder.Redirect.DISCARD).start();
    }
}
