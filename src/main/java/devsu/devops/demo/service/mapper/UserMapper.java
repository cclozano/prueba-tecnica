package devsu.devops.demo.service.mapper;

import org.modelmapper.ModelMapper;
import org.springframework.stereotype.Component;

import devsu.devops.demo.entity.User;
import devsu.devops.demo.service.dto.UserDto;

@Component
public class UserMapper {

	private final ModelMapper modelMapper;

	public UserMapper(ModelMapper modelMapper) {
		this.modelMapper = modelMapper;
	}

	public UserDto toDto(User user) {
		return modelMapper.map(user, UserDto.class);
	}

	public User toEntity(UserDto userDto) {
		return modelMapper.map(userDto, User.class);
	}
}
