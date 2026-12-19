package devsu.devops.demo.controller;

import static org.hamcrest.Matchers.greaterThanOrEqualTo;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

@AutoConfigureMockMvc
@SpringBootTest
@Transactional
@DisplayName("User controller")
public class UserControllerTest {

	@Autowired
	private MockMvc mockMvc;

	private final String relativePath = "/users";

	@Test
	@DisplayName("GET /users -> 200 OK with seeded users")
	void getUsers_statusOk() throws Exception {
		mockMvc.perform(get(relativePath).characterEncoding("utf-8"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$", hasSize(greaterThanOrEqualTo(3))));
	}

	@Test
	@DisplayName("GET /users/{id} -> 200 OK when user exists")
	void getUserById_statusOk() throws Exception {
		mockMvc.perform(get(relativePath + "/1").characterEncoding("utf-8"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.id", is(1)))
				.andExpect(jsonPath("$.dni", is("0123456789")));
	}

	@Test
	@DisplayName("GET /users/{id} -> 404 Not Found when user does not exist")
	void getUserById_notFound() throws Exception {
		mockMvc.perform(get(relativePath + "/99999").characterEncoding("utf-8"))
				.andExpect(status().isNotFound())
				.andExpect(jsonPath("$.errors[0]", is("User not found: 99999")));
	}

	@Test
	@DisplayName("GET /users/{id} -> 400 Bad Request when id is not numeric")
	void getUserById_typeMismatch() throws Exception {
		mockMvc.perform(get(relativePath + "/abc").characterEncoding("utf-8"))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors").isArray());
	}

	@Test
	@DisplayName("POST /users -> 201 Created for valid payload")
	void createUser_created() throws Exception {
		String payload = "{\"dni\":\"0912345678\",\"name\":\"Carlos Lozano\"}";

		mockMvc.perform(post(relativePath)
						.contentType(MediaType.APPLICATION_JSON)
						.content(payload))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.dni", is("0912345678")))
				.andExpect(jsonPath("$.name", is("Carlos Lozano")));
	}

	@Test
	@DisplayName("POST /users -> 400 Bad Request when DNI already exists")
	void createUser_duplicateDni_badRequest() throws Exception {
		String payload = "{\"dni\":\"0123456789\",\"name\":\"Duplicado Test\"}";

		mockMvc.perform(post(relativePath)
						.contentType(MediaType.APPLICATION_JSON)
						.content(payload))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors[0]", is("User already exists")));
	}

	@Test
	@DisplayName("POST /users -> 400 Bad Request when payload fails validation")
	void createUser_invalidPayload_badRequest() throws Exception {
		String payload = "{\"dni\":\"123\",\"name\":\"abc\"}";

		mockMvc.perform(post(relativePath)
						.contentType(MediaType.APPLICATION_JSON)
						.content(payload))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.errors").isArray());
	}

	@Test
	@DisplayName("GET /actuator/health -> 200 UP")
	void actuatorHealth_up() throws Exception {
		mockMvc.perform(get("/actuator/health"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status", is("UP")));
	}

	@Test
	@DisplayName("GET /actuator/health/liveness & readiness -> 200 UP")
	void actuatorProbes_up() throws Exception {
		mockMvc.perform(get("/actuator/health/liveness"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status", is("UP")));

		mockMvc.perform(get("/actuator/health/readiness"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status", is("UP")));
	}
}
