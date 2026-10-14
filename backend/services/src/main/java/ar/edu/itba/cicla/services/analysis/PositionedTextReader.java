package ar.edu.itba.cicla.services.analysis;

import java.io.IOException;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.pdmodel.PDDocument;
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
     * {@code baseline} es su línea base.
     */
    record Fragment(int page, String text, float x, float right, float baseline, float fontSize, boolean bold) {}

    static List<Fragment> read(byte[] pdf) throws IOException {
        try (PDDocument document = Loader.loadPDF(pdf)) {
            FragmentCollector collector = new FragmentCollector();
            collector.getText(document);
            return List.copyOf(collector.fragments);
        }
    }

    private static final class FragmentCollector extends PDFTextStripper {
        private final List<Fragment> fragments = new ArrayList<>();

        private FragmentCollector() {
            setSortByPosition(true);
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
            TextPosition first = visible.getFirst();
            TextPosition last = visible.getLast();
            fragments.add(new Fragment(getCurrentPageNo(), text(visible), first.getXDirAdj(),
                    last.getXDirAdj() + last.getWidthDirAdj(), first.getYDirAdj(), first.getFontSizeInPt(),
                    isBold(first.getFont())));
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

    // Algunos PDFs dibujan cada palabra por separado, sin un carácter de espacio entre ellas.
    private static String text(List<TextPosition> positions) {
        StringBuilder text = new StringBuilder();
        TextPosition previous = null;
        for (TextPosition position : positions) {
            if (previous != null && !isBlank(previous) && !isBlank(position)
                    && position.getXDirAdj() - (previous.getXDirAdj() + previous.getWidthDirAdj())
                    > previous.getWidthOfSpace() / 2) {
                text.append(' ');
            }
            text.append(position.getUnicode());
            previous = position;
        }
        return normalize(text.toString().replaceAll("\\s+", " "));
    }

    private static boolean isBlank(TextPosition position) {
        return position.getUnicode() == null || position.getUnicode().isBlank();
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
