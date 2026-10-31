package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ClassificationReason;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionIssue;
import ar.edu.itba.cicla.model.analysis.ExtractionIssueCode;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisDocument;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.model.analysis.ReferenceRange;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.validation.ValidationLimits;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.EOFException;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;

/** Protocolo binario interno por pipes: sin archivos clínicos temporales ni deserialización de objetos. */
final class PdfWorkerProtocol {
    private static final int MAX_RESPONSE_BYTES = 8 * 1024 * 1024;
    record Request(NewAnalysisDocument document, boolean extract, PdfProcessingLimits limits, Clock clock) {}

    static void writeRequest(DataOutputStream out, NewAnalysisDocument document, boolean extract,
                             PdfProcessingLimits limits, Clock clock) throws IOException {
        out.writeInt(limits.maxPages());
        out.writeInt(limits.maxCharacters());
        out.writeInt(limits.maxFragments());
        out.writeInt(limits.maxCells());
        out.writeInt(limits.maxRows());
        out.writeInt(limits.maxResults());
        out.writeLong(clock.millis());
        out.writeUTF(clock.getZone().getId());
        out.writeBoolean(extract);
        out.writeUTF(document.fileName());
        out.writeUTF(document.contentType());
        byte[] bytes = document.content();
        out.writeInt(bytes.length);
        out.write(bytes);
        out.flush();
    }

    static Request readRequest(DataInputStream in) throws IOException {
        int pages = in.readInt();
        int characters = in.readInt();
        int fragments = in.readInt();
        int cells = in.readInt();
        int rows = in.readInt();
        int results = in.readInt();
        var limits = new PdfProcessingLimits(pages, characters, fragments, cells, rows, results);
        var clock = Clock.fixed(Instant.ofEpochMilli(in.readLong()), ZoneId.of(in.readUTF()));
        boolean extract = in.readBoolean();
        String name = in.readUTF();
        String mime = in.readUTF();
        int length = count(in.readInt(), ValidationLimits.ANALYSIS_DOCUMENT_MAX_BYTES);
        byte[] bytes = in.readNBytes(length);
        if (bytes.length != length) throw new EOFException();
        return new Request(new NewAnalysisDocument(name, mime, bytes), extract, limits, clock);
    }

    static void writeResult(DataOutputStream out, ExtractedAnalysis result) throws IOException {
        text(out, result.analysisDate() == null ? null : result.analysisDate().toString());
        out.writeUTF(result.status().name());
        out.writeInt(result.results().size());
        for (var row : result.results()) {
            out.writeInt(row.position());
            text(out, row.originalName());
            text(out, row.value());
            out.writeUTF(row.valueType().name());
            text(out, row.unit());
            out.writeBoolean(row.referenceRange() != null);
            if (row.referenceRange() != null) {
                var range = row.referenceRange();
                text(out, range.minimum());
                text(out, range.maximum());
                text(out, range.originalText());
                text(out, range.minimumInclusive() == null ? null : range.minimumInclusive().toString());
                text(out, range.maximumInclusive() == null ? null : range.maximumInclusive().toString());
            }
            out.writeUTF(row.classification().name());
            out.writeUTF(row.classificationReason().name());
        }
        out.writeInt(result.issues().size());
        for (var issue : result.issues()) {
            out.writeInt(issue.resultPosition() == null ? -1 : issue.resultPosition());
            out.writeUTF(issue.code().name());
        }
    }

    static ExtractedAnalysis readResult(DataInputStream in, PdfProcessingLimits limits) throws IOException {
        var reader = new TextReader(in);
        String date = reader.text();
        var status = ExtractionStatus.valueOf(in.readUTF());
        int size = count(in.readInt(), limits.maxResults());
        var rows = new ArrayList<NewAnalysisResult>();
        for (int i = 0; i < size; i++) {
            int position = in.readInt();
            String name = reader.text();
            String value = reader.text();
            var type = AnalysisValueType.valueOf(in.readUTF());
            String unit = reader.text();
            ReferenceRange range = null;
            if (in.readBoolean()) {
                String min = reader.text();
                String max = reader.text();
                String original = reader.text();
                String minInclusive = reader.text();
                String maxInclusive = reader.text();
                range = new ReferenceRange(min, max, original,
                        minInclusive == null ? null : Boolean.valueOf(minInclusive),
                        maxInclusive == null ? null : Boolean.valueOf(maxInclusive));
            }
            rows.add(new NewAnalysisResult(position, name, value, type, unit, range,
                    ResultClassification.valueOf(in.readUTF()), ClassificationReason.valueOf(in.readUTF())));
        }
        int issueCount = count(in.readInt(), Math.min(Integer.MAX_VALUE, 2L * limits.maxResults() + 2));
        var issues = new ArrayList<ExtractionIssue>();
        for (int i = 0; i < issueCount; i++) {
            int position = in.readInt();
            issues.add(new ExtractionIssue(position == -1 ? null : position, ExtractionIssueCode.valueOf(in.readUTF())));
        }
        return new ExtractedAnalysis(date == null ? null : LocalDate.parse(date), status, rows, issues);
    }

    private static int count(int value, long maximum) throws IOException {
        if (value < 0 || value > maximum) throw new IOException("Invalid worker response size");
        return value;
    }

    private static void text(DataOutputStream out, String value) throws IOException {
        if (value == null) {
            out.writeInt(-1);
            return;
        }
        byte[] bytes = value.getBytes(StandardCharsets.UTF_8);
        count(bytes.length, MAX_RESPONSE_BYTES);
        out.writeInt(bytes.length);
        out.write(bytes);
    }

    private static final class TextReader {
        private final DataInputStream in;
        private int remaining = MAX_RESPONSE_BYTES;
        TextReader(DataInputStream in) {
            this.in = in;
        }
        String text() throws IOException {
            int length = in.readInt();
            if (length == -1) return null;
            count(length, remaining);
            remaining -= length;
            byte[] bytes = in.readNBytes(length);
            if (bytes.length != length) throw new EOFException();
            return new String(bytes, StandardCharsets.UTF_8);
        }
    }
}
