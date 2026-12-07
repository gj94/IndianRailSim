extends RefCounted
## One compiled shader per distinct shader text.
##
## Every detailed coach type and authored station ships its own copy of its
## shader files: 310 files, 57 distinct texts. Each Shader resource compiles
## separately the first time a material uses it (about 0.1 s on the main
## thread), so five LHB coach types compiled the same five shaders five times.
## canonical() hands back the first Shader seen with the same text, so a text
## compiles once per session whoever asks for it. Safe from loader threads.
static var _by_text := {}
static var _mutex := Mutex.new()
static var shared := 0

static func canonical(shader: Shader) -> Shader:
	if shader == null: return null
	var text := shader.code
	_mutex.lock()
	var found: Shader = _by_text.get(text)
	if found == null:
		_by_text[text] = shader
		found = shader
	elif found != shader:
		shared += 1
	_mutex.unlock()
	return found

static func distinct() -> int:
	_mutex.lock(); var count := _by_text.size(); _mutex.unlock()
	return count
