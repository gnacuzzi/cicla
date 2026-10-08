package ar.edu.itba.cicla.period;

import java.time.LocalDate;

import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class PeriodControllerTest {

    @Test
    void createsPeriodForDemoPatient() throws Exception {
        PeriodRepository repository = new PeriodRepository(null) {
            @Override
            public PeriodResponse create(long patientId, LocalDate startDate) {
                return new PeriodResponse(7L, patientId, startDate.toString());
            }
        };
        MockMvc mockMvc = mockMvc(repository);

        mockMvc.perform(post("/api/periods")
                        .contentType("application/json")
                        .content("{\"startDate\":\"2026-10-07\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(7))
                .andExpect(jsonPath("$.patientId").value(1))
                .andExpect(jsonPath("$.startDate").value("2026-10-07"));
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
