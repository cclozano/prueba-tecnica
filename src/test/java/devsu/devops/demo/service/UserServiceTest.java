package devsu.devops.demo.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import devsu.devops.demo.entity.User;
import devsu.devops.demo.exception.BadRequestException;
import devsu.devops.demo.exception.ResourceNotFoundException;
import devsu.devops.demo.repository.UserRepository;
import devsu.devops.demo.service.dto.UserDto;
import devsu.devops.demo.service.mapper.UserMapper;

@ExtendWith(MockitoExtension.class)
public class UserServiceTest {

	@InjectMocks
	private UserServiceImpl userService;

	@Mock
	private UserRepository userRepository;

	@Mock
	private UserMapper userMapper;

	@Test
	@DisplayName("findAll - Empty")
	void findAll_Empty() {
		when(userRepository.findAll()).thenReturn(new ArrayList<>());
		assertTrue(userService.findAll().isEmpty());
	}

	@Test
	@DisplayName("findAll - Returns mapped users")
	void findAll_ReturnsUsers() {
		User user = User.builder().id(1L).name("Devsu User").dni("0999999999").build();
		UserDto dto = UserDto.builder().id(1L).name("Devsu User").dni("0999999999").build();

		when(userRepository.findAll()).thenReturn(List.of(user));
		when(userMapper.toDto(user)).thenReturn(dto);

		List<UserDto> result = userService.findAll();
		assertThat(result).hasSize(1);
		assertThat(result.get(0).getDni()).isEqualTo("0999999999");
	}

	@Test
	@DisplayName("findById - Not null")
	void findById_NotNull() {
		Optional<User> user = Optional.of(User.builder()
				.id(1L)
				.name("Test")
				.dni("0999999999")
				.build());

		UserDto userDto = UserDto.builder()
				.id(1L)
				.name("Test")
				.dni("0999999999")
				.build();

		when(userRepository.findById(1L)).thenReturn(user);
		when(userMapper.toDto(user.get())).thenReturn(userDto);
		assertThat(userService.findById(1L).getName())
				.isEqualTo(user.get().getName());
	}

	@Test
	@DisplayName("findById - Not found throws ResourceNotFoundException")
	void findById_Null() {
		when(userRepository.findById(1L)).thenReturn(Optional.empty());
		Throwable exception = assertThrows(ResourceNotFoundException.class, () -> userService.findById(1L));
		assertEquals("User not found: 1", exception.getMessage());
	}

	@Test
	@DisplayName("save - Creates new user when DNI does not exist")
	void save_Success() {
		UserDto inputDto = UserDto.builder().name("Carlos Lozano").dni("0912345678").build();
		User entity = User.builder().name("Carlos Lozano").dni("0912345678").build();
		User savedEntity = User.builder().id(4L).name("Carlos Lozano").dni("0912345678").build();
		UserDto savedDto = UserDto.builder().id(4L).name("Carlos Lozano").dni("0912345678").build();

		when(userRepository.existsByDni("0912345678")).thenReturn(false);
		when(userMapper.toEntity(inputDto)).thenReturn(entity);
		when(userRepository.save(entity)).thenReturn(savedEntity);
		when(userMapper.toDto(savedEntity)).thenReturn(savedDto);

		UserDto result = userService.save(inputDto);

		assertThat(result.getId()).isEqualTo(4L);
		assertThat(result.getDni()).isEqualTo("0912345678");
		verify(userRepository).save(entity);
	}

	@Test
	@DisplayName("save - Throws BadRequestException when DNI already exists")
	void save_DuplicateDni() {
		UserDto inputDto = UserDto.builder().name("Carlos Lozano").dni("0123456789").build();
		when(userRepository.existsByDni("0123456789")).thenReturn(true);

		Throwable exception = assertThrows(BadRequestException.class, () -> userService.save(inputDto));
		assertEquals("User already exists", exception.getMessage());
	}
}
