package ar.edu.itba.cicla.health;

import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class HealthControllerTest {

    @Test
    void returnsOkWhenApplicationAndDatabaseAreUp() throws Exception {
        MockMvc mockMvc = mockMvcFor(HealthResponse.up());

        mockMvc.perform(get("/api/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"))
                .andExpect(jsonPath("$.application").value("UP"))
                .andExpect(jsonPath("$.database").value("UP"));
    }

    @Test
    void returnsServiceUnavailableWhenDatabaseIsDown() throws Exception {
        MockMvc mockMvc = mockMvcFor(HealthResponse.databaseDown());

        mockMvc.perform(get("/api/health"))
                .andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.status").value("DOWN"))
                .andExpect(jsonPath("$.application").value("UP"))
                .andExpect(jsonPath("$.database").value("DOWN"));
    }

    private MockMvc mockMvcFor(HealthResponse response) {
        HealthService healthService = new HealthService(null) {
            @Override
            public HealthResponse check() {
                return response;
            }
        };

        return MockMvcBuilders
                .standaloneSetup(new HealthController(healthService))
                .build();
    }
}
