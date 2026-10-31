package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;

/** Contadores de una única extracción. Se comprueban antes de acumular el elemento siguiente. */
final class PdfProcessingBudget {
    final PdfProcessingLimits limits;
    private long decodedCharacters;
    private long pages;
    private long positionedCharacters;
    private long fragments;
    private long cells;
    private long inputRows;
    private long assembledRows;
    private long results;

    PdfProcessingBudget(PdfProcessingLimits limits) { this.limits = limits; }

    void page() { PdfProcessingLimits.requireWithin(++pages, limits.maxPages()); }

    void decodedCharacters(int count) {
        PdfProcessingLimits.requireWithin(decodedCharacters + count, limits.maxCharacters());
        decodedCharacters += count;
    }
    void positionedCharacter() { PdfProcessingLimits.requireWithin(++positionedCharacters, limits.maxCharacters()); }
    void fragment() { PdfProcessingLimits.requireWithin(++fragments, limits.maxFragments()); }
    void cell() { PdfProcessingLimits.requireWithin(++cells, limits.maxCells()); }
    void inputRow() { PdfProcessingLimits.requireWithin(++inputRows, limits.maxRows()); }
    void assembledRow() { PdfProcessingLimits.requireWithin(++assembledRows, limits.maxRows()); }
    void result() { PdfProcessingLimits.requireWithin(++results, limits.maxResults()); }
}
