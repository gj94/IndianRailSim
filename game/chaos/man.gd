extends RefCounted
## One person at work in chaos mode (docs/chaos-view.md). Made by kit.gd man(). Nothing of him moves
## by script: he is told when something changes (stand clear, back to work, show a flag) and the
## shader (game/shaders/chaos_figure.gdshader) does it in his own time.
var kit
var nodes: Array[GeometryInstance3D] = []
var person: Vector4      # seed, pose, tempo, when his loop began
var trip := Vector4.ZERO # where he stands clear, in his own frame, and the turn there
var gate := Vector4(0, 0, 1, 0)
var signs := Vector4.ZERO
var look := Vector4.ZERO
var home: Transform3D    # in the part's own space
var clear := false       # told to stand clear
var delay := 0.0         # he is this much slower than the first to go
var seconds := 1.0       # the way there takes

func _tell(name: StringName, value: Vector4) -> void:
	for node in nodes: node.set_instance_shader_parameter(name, value)

## Stands clear of the track, or goes back to his work. `at_once`: it was so before anybody looked.
func stand_clear(on: bool, at_once: bool = false) -> void:
	if on == clear and not at_once: return
	clear = on
	var now: float = kit.clock()
	if at_once:
		gate = Vector4(fposmod(now - 900.0, kit.WRAP), 1.0, seconds, 0) if on else Vector4(0, 0, 1, 0)
	else:
		var begins := now + delay
		gate = Vector4(fposmod(begins, kit.WRAP), 1.0 if on else -1.0, seconds, 0)
		if not on:
			# (All of a gang that work in time begin again together: when the last of them is back.)
			person.w = fposmod(now + kit.LONGEST_WALK, kit.WRAP) if person.y == 1.0 else fposmod(begins + seconds, kit.WRAP)
			_tell(&"person", person)
	_tell(&"gate", gate)

## Walks off for good to `place` (as `aside`), `after` seconds from now; or, `came` true, comes from there to his
## work, having set off `after` seconds ago.
func walk(place: Transform3D, after: float, came: bool = false) -> void:
	var own: Transform3D = home.affine_inverse() * place
	var way := Vector2(own.origin.x, own.origin.z).length()
	var far := Vector4(own.origin.x, own.origin.y, own.origin.z, atan2(own.basis.z.x, own.basis.z.z))
	gate = Vector4(fposmod(kit.clock() + (-after if came else after), kit.WRAP), -1.0 if came else 1.0, way / 1.3 + 1.0, 0)
	if came: person.w = fposmod(gate.x + gate.z, kit.WRAP); _tell(&"person", person)
	else: trip = far; clear = true
	for node in nodes: node.custom_aabb = node.custom_aabb.merge(AABB(own.origin - Vector3(2, 3, 2), Vector3(4, 7, 4)))
	_tell(&"trip", far); _tell(&"gate", gate)

## Whether he is on his way now.
func moving() -> bool:
	var since := fposmod(kit.clock() - gate.x + 64.0, kit.WRAP) - 64.0
	return gate.y != 0.0 and since < gate.z

## He came by walk(): from now on `place` (the space his home is in) is where he stands clear.
func back_from(place: Transform3D) -> void:
	var own: Transform3D = home.affine_inverse() * place
	trip = Vector4(own.origin.x, own.origin.y, own.origin.z, atan2(own.basis.z.x, own.basis.z.z))
	if not moving() and not clear: gate = Vector4(0, 0, 1, 0); _tell(&"gate", gate)
	_tell(&"trip", trip)

## The place he stands clear at, after he came by walk().
func settle() -> void: _tell(&"trip", trip)

## Turns his head this way (radians to his left, in the frame he stands in now).
func watch(yaw: float, how_much: float = 1.0) -> void:
	if absf(look.y - yaw) < .03 and is_equal_approx(look.w, how_much): return
	look = Vector4(look.y, yaw, fposmod(kit.clock(), kit.WRAP), how_much)
	_tell(&"look", look)

## What he shows a train: "none", "red" or "green".
func show_flag(what: String, at_once: bool = false) -> void:
	var code := float(["none", "red", "green"].find(what))
	if signs.y == code and not at_once: return
	signs = Vector4(code if at_once else signs.y, code, fposmod(kit.clock(), kit.WRAP), signs.w)
	_tell(&"signs", signs)

## The people's clock comes round every 68 minutes: an old start is moved up so that it stays past.
func keep() -> void:
	if gate.y == 0.0: return
	var since := fposmod(kit.clock() - gate.x + 64.0, kit.WRAP) - 64.0
	if since > 1500.0: gate.x = fposmod(kit.clock() - 900.0, kit.WRAP); _tell(&"gate", gate)

func set_visible(on: bool) -> void:
	for node in nodes: node.visible = on

func free_nodes() -> void:
	for node in nodes: node.queue_free()
	nodes.clear()
