package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import ar.edu.itba.cicla.services.analysis.AnalysisDateFinder.FoundDate;
import ar.edu.itba.cicla.services.analysis.FragmentClassifier.Cell;
import ar.edu.itba.cicla.services.analysis.RowAssembler.Row;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.time.Clock;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import org.springframework.stereotype.Component;

/** Extractor de informes con texto seleccionable; no aplica OCR (contrato, sección 9.1). */
@Component
public class PdfLabReportExtractor implements LabReportExtractor {
    private final Clock clock;
    private final PdfProcessingLimits limits;

    /** @param clock define "hoy", para descartar fechas futuras. */
    public PdfLabReportExtractor(Clock clock, PdfProcessingLimits limits) {
        this.clock = clock;
        this.limits = limits;
    }

    @Override
    public ExtractedAnalysis extract(byte[] pdf) {
        var budget = new PdfProcessingBudget(limits);
        List<Cell> cells;
        try {
            cells = FragmentClassifier.classify(PositionedTextReader.read(pdf, budget), budget);
        } catch (IOException exception) {
            throw new UncheckedIOException(exception);
        }
        List<Row> rows = RowAssembler.assemble(cells, budget);
        List<NewAnalysisResult> results = new ArrayList<>(rows.size());
        for (Row row : rows) {
            results.add(result(results.size(), row));
        }
        FoundDate date = AnalysisDateFinder.find(cells, LocalDate.now(clock));
        return date == null ? ExtractedAnalysis.of(null, false, results)
                : ExtractedAnalysis.of(date.date(), date.needsReview(), results);
    }

    private static NewAnalysisResult result(int position, Row row) {
        return new NewAnalysisResult(position, row.name(), row.value(), valueType(row), row.unit(),
                ReferenceRangeParser.parse(row.range()), ResultClassification.UNCLASSIFIED);
    }

    // Un título ("1:80") es una dilución, no una medición que se pueda graficar: se trata como cualitativo.
    // Un intervalo informado como valor ("2 - 4") no es un número exacto ni un límite: queda sin tipo.
    static AnalysisValueType valueType(Row row) {
        if (FragmentClassifier.isBound(row.value())) return AnalysisValueType.NUMERIC_BOUND;
        if (FragmentClassifier.isTiter(row.value())) return AnalysisValueType.QUALITATIVE;
        return switch (row.valueKind()) {
            case NUMBER -> AnalysisValueType.NUMERIC;
            case TEXT -> AnalysisValueType.QUALITATIVE;
            default -> AnalysisValueType.UNKNOWN;
        };
    }
}
