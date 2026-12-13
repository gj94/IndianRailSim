extends RefCounted
## The renderer keeps every mesh's own shader values (a coach's door openings, wear and wet,
## a lit saloon's lamps) in one buffer of fixed size, sixteen places a mesh. The engine's
## default holds 4,096 meshes; several trains at a station with people aboard need more, and
## with the buffer full each new mesh was slow to place and then went without its values
## (frames of 230-300 ms and 1 s on a night arrival at Ernakulam Junction, 13 Dec 2026;
## "Too many instances using shader instance variables" in the log).

func test_the_buffer_holds_the_meshes_of_a_busy_station() -> Variant:
	var size := int(ProjectSettings.get_setting("rendering/limits/global_shader_variables/buffer_size", 65536))
	if size < 262144: return "rendering/limits/global_shader_variables/buffer_size is %d: room for %d meshes with their own shader values, and a busy station needs over 4,096 (project.godot)" % [size, size / 16]
	return true
