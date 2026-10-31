package ar.edu.itba.cicla.webapp.analysis;

import ar.edu.itba.cicla.services.auth.LoginServiceImpl;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.UUID;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.encryption.AccessPermission;
import org.apache.pdfbox.pdmodel.encryption.StandardProtectionPolicy;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {"cicla.pdf.max-pages=2", "cicla.pdf.max-characters=200",
        "cicla.pdf.max-fragments=100", "cicla.pdf.max-cells=200", "cicla.pdf.max-rows=20", "cicla.pdf.max-results=1"})
@AutoConfigureMockMvc
@Testcontainers
class PdfProcessingLimitsIntegrationTest {
    @Container static final PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:17-alpine");
    @DynamicPropertySource static void database(DynamicPropertyRegistry properties) {
        properties.add("spring.datasource.url", postgres::getJdbcUrl);
        properties.add("spring.datasource.username", postgres::getUsername);
        properties.add("spring.datasource.password", postgres::getPassword);
    }
    private static final String TOKEN = "a".repeat(43);
    @Autowired JdbcTemplate jdbc;
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;

    @BeforeEach void fixture() {
        jdbc.execute("TRUNCATE patients RESTART IDENTITY CASCADE");
        jdbc.update("INSERT INTO patients (id,first_name,last_name) VALUES (101,'Paciente','Sintética')");
        jdbc.update("INSERT INTO patient_accounts(patient_id,email,password_hash,email_verified_at) VALUES (101,'synthetic@example.test','synthetic',CURRENT_TIMESTAMP)");
        jdbc.update("INSERT INTO patient_sessions(token_hash,patient_id,created_at,expires_at) VALUES (?,101,CURRENT_TIMESTAMP,CURRENT_TIMESTAMP+INTERVAL '1 day')", LoginServiceImpl.hash(TOKEN));
    }

    @ParameterizedTest @ValueSource(strings = {"/api/analyses", "/api/other-studies"})
    void tooManyPagesRejectsWithoutRowsAndLeavesKeyAvailableForAValidUpload(String path) throws Exception {
        UUID key = UUID.randomUUID();
        reject(path, key, pdf(3, 1, 0, false), "PDF_PROCESSING_LIMIT_EXCEEDED");
        assertEmpty();
        byte[] valid = pdf(2, 1, 0, false); // Páginas exactamente en el límite.
        JsonNode first = upload(path, key, valid);
        JsonNode retry = upload(path, key, valid);
        assertEquals(first.path("id"), retry.path("id"));
        assertEquals(1, count("analysis_documents"));
        String document = path + "/" + first.path("id").asLong() + "/document";
        mvc.perform(get(document).header("Authorization", "Bearer " + TOKEN))
                .andExpect(status().isOk()).andExpect(content().bytes(valid));
    }

    @Test void denseTextRejectsBloodExtractionButOtherStudiesDoNotExtractText() throws Exception {
        byte[] dense = pdf(1, 0, 201, false);
        reject("/api/analyses", UUID.randomUUID(), dense, "PDF_PROCESSING_LIMIT_EXCEEDED");
        assertEmpty();
        JsonNode study = upload("/api/other-studies", UUID.randomUUID(), dense);
        assertEquals(1, count("other_studies"));
        assertEquals(0, count("blood_analyses"));
        mvc.perform(get("/api/other-studies/" + study.path("id").asLong() + "/document")
                .header("Authorization", "Bearer " + TOKEN))
                .andExpect(status().isOk()).andExpect(content().bytes(dense));
    }

    @Test void resultOverflowIsRejectedInsteadOfStoredAsFailedOrTruncatedAndRetryStaysIdempotent() throws Exception {
        UUID key = UUID.randomUUID();
        reject("/api/analyses", key, pdf(1, 2, 0, false), "PDF_PROCESSING_LIMIT_EXCEEDED");
        assertEmpty();
        byte[] valid = pdf(1, 1, 0, false);
        JsonNode first = upload("/api/analyses", key, valid);
        assertEquals("PENDING_REVIEW", first.path("status").asText());
        assertEquals(1, first.path("results").size());
        assertEquals(first.path("id"), upload("/api/analyses", key, valid).path("id"));
        assertEquals(1, count("blood_analyses"));
        assertEquals(1, count("blood_analysis_results"));
        assertEquals(1, count("analysis_documents"));
        mvc.perform(request("/api/analyses", key, pdf(2, 1, 0, false)))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("IDEMPOTENCY_KEY_REUSED"));
        assertEquals(1, count("analysis_documents"));
    }

    @ParameterizedTest @ValueSource(strings = {"/api/analyses", "/api/other-studies"})
    void invalidAndProtectedDocumentsKeepTheirExistingRejectionsWithoutPersistence(String path) throws Exception {
        reject(path, UUID.randomUUID(), pdf(1, 1, 0, true), "PASSWORD_PROTECTED_PDF");
        reject(path, UUID.randomUUID(), "%PDF-1.7 corrupt".getBytes(StandardCharsets.UTF_8), "INVALID_PDF");
        mvc.perform(request(path, UUID.randomUUID(), "not a pdf".getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isUnsupportedMediaType())
                .andExpect(jsonPath("$.code").value("UNSUPPORTED_DOCUMENT_TYPE"));
        assertEmpty();
    }

    private void reject(String path, UUID key, byte[] pdf, String code) throws Exception {
        mvc.perform(request(path, key, pdf)).andExpect(status().isUnprocessableEntity())
                .andExpect(content().contentTypeCompatibleWith("application/json"))
                .andExpect(jsonPath("$.code").value(code)).andExpect(jsonPath("$.message").isString())
                .andExpect(jsonPath("$.fieldErrors").isMap());
    }
    private JsonNode upload(String path, UUID key, byte[] pdf) throws Exception {
        return json.readTree(mvc.perform(request(path, key, pdf)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsByteArray());
    }
    private MockMultipartHttpServletRequestBuilder request(String path, UUID key, byte[] pdf) {
        var request = multipart(path).file(new MockMultipartFile("document", "synthetic.pdf", "application/pdf", pdf));
        request.header("Authorization", "Bearer " + TOKEN).header("Idempotency-Key", key.toString());
        if (path.equals("/api/other-studies")) request.param("studyDate", "2026-10-10").param("category", "ULTRASOUND");
        return request;
    }
    private int count(String table) { return jdbc.queryForObject("SELECT count(*) FROM " + table, Integer.class); }
    private void assertEmpty() {
        for (String table : new String[]{"analysis_documents", "blood_analyses", "blood_analysis_results", "other_studies"})
            assertEquals(0, count(table), table);
    }
    private static byte[] pdf(int pages, int results, int characters, boolean protectedPdf) throws Exception {
        try (var document = new PDDocument(); var output = new ByteArrayOutputStream()) {
            var font = new PDType1Font(Standard14Fonts.FontName.HELVETICA);
            for (int pageIndex = 0; pageIndex < pages; pageIndex++) {
                var page = new PDPage();
                document.addPage(page);
                if (pageIndex != 0) continue;
                try (var content = new PDPageContentStream(document, page)) {
                    if (characters > 0) text(content, font, "A".repeat(characters), 30, 700);
                    for (int i = 0; i < results; i++) {
                        text(content, font, i == 0 ? "Glucosa" : "Urea", 30, 650 - 20 * i);
                        text(content, font, "90", 250, 650 - 20 * i);
                        text(content, font, "mg/dl", 310, 650 - 20 * i);
                        text(content, font, "70-99", 400, 650 - 20 * i);
                    }
                }
            }
            if (protectedPdf) document.protect(new StandardProtectionPolicy("synthetic-owner", "synthetic-reader", new AccessPermission()));
            document.save(output);
            return output.toByteArray();
        }
    }
    private static void text(PDPageContentStream content, PDType1Font font, String text, float x, float y) throws Exception {
        content.beginText();
        content.setFont(font, 8);
        content.newLineAtOffset(x, y);
        content.showText(text);
        content.endText();
    }
}
