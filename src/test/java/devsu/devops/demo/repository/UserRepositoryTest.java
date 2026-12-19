package devsu.devops.demo.repository;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jpa.test.autoconfigure.TestEntityManager;

import devsu.devops.demo.entity.User;

@DataJpaTest
public class UserRepositoryTest {

	@Autowired
	private TestEntityManager entityManager;

	@Autowired
	private UserRepository userRepository;

	@Test
	public void findById_thenReturnClient() {
		User user = User.builder()
				.name("Test1")
				.dni("0999999999")
				.build();

		User persisted = entityManager.persistAndFlush(user);

		User userResult = userRepository.findById(persisted.getId()).orElseThrow();

		assertThat(userResult.getName()).isEqualTo(user.getName());
		assertThat(userResult.getDni()).isEqualTo(user.getDni());
		assertThat(userRepository.existsByDni("0999999999")).isTrue();
		assertThat(userRepository.existsByDni("0000000000")).isFalse();
	}
}
