package ar.edu.itba.cicla.period;

import java.time.LocalDate;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PeriodControllerTest {

    @Test
    void listsPeriodsForDemoPatient() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public List<PeriodResponse> findByPatientId(long patientId) {
                assertEquals(1L, patientId);
                return List.of(new PeriodResponse(7L, patientId, "2026-10-07", 5));
            }
        };
        mockMvc(repository).perform(get("/api/periods"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].id").value(7))
                .andExpect(jsonPath("$[0].patientId").value(1))
                .andExpect(jsonPath("$[0].startDate").value("2026-10-07"))
                .andExpect(jsonPath("$[0].durationDays").value(5))
                .andExpect(jsonPath("$[0].endDate").value("2026-10-11"));
    }

    @Test
    void listsEmptyHistory() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public List<PeriodResponse> findByPatientId(long patientId) {
                return List.of();
            }
        };
        mockMvc(repository).perform(get("/api/periods"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$").isEmpty());
    }

    @Test
    void createsPeriodForDemoPatient() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public PeriodResponse create(long patientId, LocalDate startDate, int durationDays) {
                assertEquals(5, durationDays);
                return new PeriodResponse(7L, patientId, startDate.toString(), durationDays);
            }
        };
        MockMvc mockMvc = mockMvc(repository);

        mockMvc.perform(post("/api/periods")
                        .contentType("application/json")
                        .content("{\"startDate\":\"2026-10-07\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.patientId").value(1))
                .andExpect(jsonPath("$.startDate").value("2026-10-07"))
                .andExpect(jsonPath("$.durationDays").value(5))
                .andExpect(jsonPath("$.endDate").value("2026-10-11"));
    }

    @Test
    void returnsBadRequestWhenStartDateIsMissing() throws Exception {
        MockMvc mockMvc = mockMvc(new PeriodRepository(null));

        mockMvc.perform(post("/api/periods")
                        .contentType("application/json")
                        .content("{}"))
                .andExpect(status().isBadRequest());
    }

    private MockMvc mockMvc(PeriodRepository repository) {
        return MockMvcBuilders
                .standaloneSetup(new PeriodController(new PeriodService(repository)))
                .build();
    }
}
