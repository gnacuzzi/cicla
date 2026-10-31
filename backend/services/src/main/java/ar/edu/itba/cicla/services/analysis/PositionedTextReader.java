package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.model.analysis.PdfProcessingLimits;
import java.io.IOException;
import java.io.Writer;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.font.PDFont;
import org.apache.pdfbox.text.PDFTextStripper;
import org.apache.pdfbox.text.TextPosition;

/**
 * Lee el texto de un PDF en fragmentos con su posición. En los informes de laboratorio el nombre, el
 * valor y el rango de un resultado no siempre comparten la línea base, por lo que el texto plano no
 * alcanza para reconstruir las filas.
 */
final class PositionedTextReader {
    /** Separación, medida en anchos de espacio, a partir de la cual dos textos son columnas distintas. */
    private static final float COLUMN_GAP_IN_SPACES = 3;

    private PositionedTextReader() {}

    /**
     * Texto contiguo de una página: una palabra o varias separadas por espacios simples. Un espacio
     * mayor, como el que separa columnas, inicia otro fragmento. Las coordenadas están en puntos con
     * origen en la esquina superior izquierda: {@code x} y {@code right} delimitan el fragmento y
     * {@code baseline} es su línea base. {@code charStarts} y {@code charEnds} guardan dónde empieza y
     * termina cada carácter del texto, para poder dividirlo con precisión.
     */
    record Fragment(int page, String text, float x, float right, float baseline, float fontSize, boolean bold,
                    float[] charStarts, float[] charEnds) {
        /** Fragmento sin posiciones por carácter: se reparten en partes iguales. */
        Fragment(int page, String text, float x, float right, float baseline, float fontSize, boolean bold) {
            this(page, text, x, right, baseline, fontSize, bold, evenly(text, x, right, true),
                    evenly(text, x, right, false));
        }

        private static float[] evenly(String text, float x, float right, boolean starts) {
            float[] positions = new float[text.length()];
            float width = (right - x) / Math.max(1, text.length());
            for (int i = 0; i < positions.length; i++) positions[i] = x + width * (starts ? i : i + 1);
            return positions;
        }
    }

    static List<Fragment> read(byte[] pdf) throws IOException {
        return read(pdf, new PdfProcessingBudget(PdfProcessingLimits.DEFAULT));
    }

    static List<Fragment> read(byte[] pdf, PdfProcessingBudget budget) throws IOException {
        try (PDDocument document = Loader.loadPDF(pdf); Writer output = Writer.nullWriter()) {
            PdfProcessingLimits.requireWithin(document.getNumberOfPages(), budget.limits.maxPages());
            FragmentCollector collector = new FragmentCollector(budget);
            collector.writeText(document, output);
            return List.copyOf(collector.fragments);
        }
    }

    private static final class FragmentCollector extends PDFTextStripper {
        private final List<Fragment> fragments = new ArrayList<>();
        private final PdfProcessingBudget budget;

        private FragmentCollector(PdfProcessingBudget budget) {
            this.budget = budget;
            setSortByPosition(true);
        }

        @Override
        protected void startPage(PDPage page) throws IOException {
            budget.page();
            super.startPage(page);
        }

        @Override
        protected void processTextPosition(TextPosition position) {
            String unicode = position.getUnicode();
            budget.decodedCharacters(Math.max(1, unicode == null ? 0 : unicode.length()));
            super.processTextPosition(position);
        }

        // PDFTextStripper agrupa el texto de una línea, a veces incluso a través de columnas. Se corta
        // donde cambia la negrita (el valor queda a un espacio de la unidad) y donde hay un hueco de
        // columna entre dos caracteres visibles.
        @Override
        protected void writeString(String text, List<TextPosition> positions) {
            List<TextPosition> run = new ArrayList<>();
            TextPosition previousVisible = null;
            for (TextPosition position : positions) {
                if (!isBlank(position)) {
                    if (previousVisible != null && (isBold(position.getFont()) != isBold(previousVisible.getFont())
                            || isColumnGap(previousVisible, position))) {
                        addFragment(run);
                        run = new ArrayList<>();
                    }
                    previousVisible = position;
                }
                run.add(position);
            }
            addFragment(run);
        }

        // Los espacios de los bordes se descartan para que las coordenadas sean las del texto visible.
        private void addFragment(List<TextPosition> run) {
            List<TextPosition> visible = trim(run);
            if (visible.isEmpty()) return;
            budget.fragment();
            TextPosition first = visible.getFirst();
            TextPosition last = visible.getLast();
            PositionedText text = text(visible, budget);
            fragments.add(new Fragment(getCurrentPageNo(), text.text(), first.getXDirAdj(),
                    last.getXDirAdj() + last.getWidthDirAdj(), first.getYDirAdj(), first.getFontSizeInPt(),
                    isBold(first.getFont()), text.starts(), text.ends()));
        }
    }

    private static boolean isColumnGap(TextPosition previous, TextPosition next) {
        float gap = next.getXDirAdj() - (previous.getXDirAdj() + previous.getWidthDirAdj());
        return gap > previous.getWidthOfSpace() * COLUMN_GAP_IN_SPACES;
    }

    private static List<TextPosition> trim(List<TextPosition> run) {
        int start = 0;
        int end = run.size();
        while (start < end && isBlank(run.get(start))) start++;
        while (end > start && isBlank(run.get(end - 1))) end--;
        return run.subList(start, end);
    }

    private record PositionedText(String text, float[] starts, float[] ends) {}

    /**
     * Arma el texto visible con la posición de cada carácter. Algunos PDFs dibujan cada palabra por
     * separado, sin un carácter de espacio entre ellas: ahí se agrega un espacio. Los espacios seguidos,
     * incluidos los no separables, se reducen a uno.
     */
    private static PositionedText text(List<TextPosition> positions, PdfProcessingBudget budget) {
        StringBuilder text = new StringBuilder();
        List<Float> starts = new ArrayList<>();
        List<Float> ends = new ArrayList<>();
        TextPosition previous = null;
        for (TextPosition position : positions) {
            float start = position.getXDirAdj();
            float end = start + position.getWidthDirAdj();
            if (isBlank(position)) {
                append(text, starts, ends, " ", start, end, budget);
            } else {
                if (previous != null && !isBlank(previous)
                        && start - (previous.getXDirAdj() + previous.getWidthDirAdj()) > previous.getWidthOfSpace() / 2) {
                    append(text, starts, ends, " ", start, start, budget);
                }
                append(text, starts, ends, normalize(position.getUnicode()), start, end, budget);
            }
            previous = position;
        }
        float[] startArray = new float[starts.size()];
        float[] endArray = new float[ends.size()];
        for (int i = 0; i < startArray.length; i++) {
            startArray[i] = starts.get(i);
            endArray[i] = ends.get(i);
        }
        return new PositionedText(text.toString(), startArray, endArray);
    }

    private static void append(StringBuilder text, List<Float> starts, List<Float> ends, String characters,
                               float start, float end, PdfProcessingBudget budget) {
        for (char character : characters.toCharArray()) {
            if (character == ' ' && (text.isEmpty() || text.charAt(text.length() - 1) == ' ')) continue;
            budget.positionedCharacter();
            text.append(character);
            starts.add(start);
            ends.add(end);
        }
    }

    // El espacio no separable (U+00A0) se usa en algunos informes para la sangría.
    private static boolean isBlank(TextPosition position) {
        String unicode = position.getUnicode();
        return unicode == null || unicode.chars().allMatch(c -> Character.isWhitespace(c) || Character.isSpaceChar(c));
    }

    // Igual que PDFTextStripper, solo descompone ligaduras y formas de presentación (como "ﬁ"); el
    // resto del texto, incluido "µ", se conserva tal como figura en el documento.
    private static String normalize(String text) {
        StringBuilder normalized = new StringBuilder(text.length());
        text.codePoints().forEach(codePoint -> {
            String character = Character.toString(codePoint);
            boolean presentationForm = (codePoint >= 0xFB00 && codePoint <= 0xFDFF)
                    || (codePoint >= 0xFE70 && codePoint <= 0xFEFF);
            normalized.append(presentationForm ? Normalizer.normalize(character, Normalizer.Form.NFKC) : character);
        });
        return normalized.toString();
    }

    private static boolean isBold(PDFont font) {
        return font != null && font.getName() != null && font.getName().toLowerCase(Locale.ROOT).contains("bold");
    }
}
