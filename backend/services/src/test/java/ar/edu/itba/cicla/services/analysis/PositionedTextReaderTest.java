package ar.edu.itba.cicla.services.analysis;

import ar.edu.itba.cicla.services.analysis.PositionedTextReader.Fragment;
import ar.edu.itba.cicla.services.analysis.fixtures.LabReportFixtures;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.List;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PositionedTextReaderTest {
    private static final PDType1Font REGULAR = new PDType1Font(Standard14Fonts.FontName.HELVETICA);
    private static final PDType1Font BOLD = new PDType1Font(Standard14Fonts.FontName.HELVETICA_BOLD);
    private static final float TOP = PDRectangle.A4.getHeight();

    @Test
    void readsNameValueUnitAndRangeAsSeparateFragmentsWithTheirPosition() throws IOException {
        List<Fragment> fragments = PositionedTextReader.read(LabReportFixtures.THYROID_PANEL.content());

        Fragment name = find(fragments, "GLUCEMIA");
        Fragment value = find(fragments, "91");
        Fragment unit = find(fragments, "mg/dl");
        Fragment range = find(fragments, "70-99");
        assertTrue(name.bold());
        assertTrue(value.bold());
        assertFalse(unit.bold());
        assertTrue(name.right() < value.x() && value.right() < unit.x() && unit.right() < range.x());
        // En las determinaciones destacadas el valor y el rango quedan por encima del nombre.
        assertTrue(value.baseline() < name.baseline() && name.baseline() - range.baseline() < 4);
        assertEquals(1, name.page());
    }

    @Test
    void keepsMultiWordTextAndOriginalCharacters() throws IOException {
        List<Fragment> fragments = PositionedTextReader.read(LabReportFixtures.THYROID_PANEL.content());

        find(fragments, "AC-ANTI PEROXIDASA");
        find(fragments, "ULTRASENSIBLE- ATPO");
        find(fragments, "< 15,0");
        find(fragments, "µUI/mL");
    }

    @Test
    void numbersEveryPageAndRepeatsTheColumnHeader() throws IOException {
        List<Fragment> fragments = PositionedTextReader.read(LabReportFixtures.COMPLETE_CHECKUP.content());

        for (int page = 1; page <= LabReportFixtures.COMPLETE_CHECKUP.pages(); page++) {
            int current = page;
            assertTrue(fragments.stream().anyMatch(f -> f.page() == current && f.text().equals("Determinación")),
                    () -> "Falta la cabecera en la página " + current);
        }
        assertEquals(5, find(fragments, "EXAMEN DE ORINA").page());
    }

    // Como en los informes reales: el valor en negrita queda a un espacio de la unidad.
    @Test
    void splitsBoldValueFromAdjacentUnit() throws IOException {
        byte[] pdf = pdf(content -> {
            content.beginText();
            content.newLineAtOffset(311, TOP - 300);
            content.setFont(BOLD, 8);
            content.showText("4,85");
            content.setFont(REGULAR, 8);
            content.showText(" 10e12/L");
            content.endText();
        });

        List<Fragment> fragments = PositionedTextReader.read(pdf);

        Fragment value = find(fragments, "4,85");
        Fragment unit = find(fragments, "10e12/L");
        assertTrue(value.bold());
        assertFalse(unit.bold());
        assertTrue(value.right() < unit.x());
    }

    // Como en los informes reales: el rango puede empezar con espacios que no se ven.
    @Test
    void positionsTextWhereItIsVisibleIgnoringSurroundingSpaces() throws IOException {
        // Los espacios iniciales se dibujan pero no se ven: el fragmento empieza después de ellos.
        byte[] pdf = pdf(content -> {
            content.beginText();
            content.setFont(REGULAR, 8);
            content.newLineAtOffset(390, TOP - 300);
            content.showText("               3,93-5,22   ");
            content.endText();
        });

        Fragment range = find(PositionedTextReader.read(pdf), "3,93-5,22");

        float leadingSpaces = REGULAR.getStringWidth(" ".repeat(15)) / 1000 * 8;
        assertEquals(390 + leadingSpaces, range.x(), 0.5f);
    }

    // Como en los informes reales: nombre y valor en negrita dentro de un mismo bloque de texto.
    @Test
    void splitsTextSeparatedByAColumnGap() throws IOException {
        byte[] pdf = pdf(content -> {
            content.beginText();
            content.setFont(BOLD, 11);
            content.newLineAtOffset(28, TOP - 265);
            content.showTextWithPositioning(new Object[]{"GLUCEMIA", -19000f, "83"});
            content.endText();
        });

        List<Fragment> fragments = PositionedTextReader.read(pdf);

        assertTrue(find(fragments, "GLUCEMIA").right() < find(fragments, "83").x());
    }

    private static Fragment find(List<Fragment> fragments, String text) {
        return fragments.stream().filter(fragment -> fragment.text().equals(text)).findFirst()
                .orElseThrow(() -> new AssertionError("No se leyó '" + text + "' en " + fragments.stream()
                        .map(Fragment::text).toList()));
    }

    private interface Drawing {
        void draw(PDPageContentStream content) throws IOException;
    }

    private static byte[] pdf(Drawing drawing) throws IOException {
        try (PDDocument document = new PDDocument(); ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            PDPage page = new PDPage(PDRectangle.A4);
            document.addPage(page);
            try (PDPageContentStream content = new PDPageContentStream(document, page)) {
                drawing.draw(content);
            }
            document.save(output);
            return output.toByteArray();
        }
    }
}
