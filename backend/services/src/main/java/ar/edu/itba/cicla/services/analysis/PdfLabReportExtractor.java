package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.interfaces.analysis.LabReportExtractor;
import ar.edu.itba.cicla.model.analysis.AnalysisValueType;
import ar.edu.itba.cicla.model.analysis.ExtractedAnalysis;
import ar.edu.itba.cicla.model.analysis.ExtractionStatus;
import ar.edu.itba.cicla.model.analysis.NewAnalysisResult;
import ar.edu.itba.cicla.model.analysis.ResultClassification;
import ar.edu.itba.cicla.services.analysis.RowAssembler.Row;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.List;
import org.springframework.stereotype.Component;

/** Extractor de informes con texto seleccionable; no aplica OCR (contrato, sección 9.1). */
@Component
public class PdfLabReportExtractor implements LabReportExtractor {
    @Override
    public ExtractedAnalysis extract(byte[] pdf) {
        List<Row> rows;
        try {
            rows = RowAssembler.assemble(FragmentClassifier.classify(PositionedTextReader.read(pdf)));
        } catch (IOException exception) {
            throw new UncheckedIOException(exception);
        }
        if (rows.isEmpty()) return ExtractedAnalysis.failed();

        List<NewAnalysisResult> results = new ArrayList<>(rows.size());
        for (Row row : rows) results.add(result(results.size(), row));
        // Sin fecha, unidad ni rango la extracción queda parcial hasta SCRUM-40 (contrato, sección 9.1).
        return new ExtractedAnalysis(null, ExtractionStatus.PARTIAL, results);
    }

    private static NewAnalysisResult result(int position, Row row) {
        return new NewAnalysisResult(position, row.name(), row.value(), valueType(row), null, null,
                ResultClassification.UNCLASSIFIED);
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
