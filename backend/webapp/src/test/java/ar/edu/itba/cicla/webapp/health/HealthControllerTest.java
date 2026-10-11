package ar.edu.itba.cicla.webapp.health;

import ar.edu.itba.cicla.model.health.HealthReport;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class HealthControllerTest {
    @Test
    void returnsOkWhenApplicationAndDatabaseAreUp() throws Exception {
        mvc(HealthReport.up()).perform(get("/api/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"))
                .andExpect(jsonPath("$.application").value("UP"))
                .andExpect(jsonPath("$.database").value("UP"));
    }

    @Test
    void returnsServiceUnavailableWhenDatabaseIsDown() throws Exception {
        mvc(HealthReport.databaseDown()).perform(get("/api/health"))
                .andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.status").value("DOWN"))
                .andExpect(jsonPath("$.application").value("UP"))
                .andExpect(jsonPath("$.database").value("DOWN"));
    }

    private MockMvc mvc(HealthReport report) {
        return MockMvcBuilders.standaloneSetup(new HealthController(() -> report)).build();
    }
}
