extends "res://tools/glass_bench.gd"
## The windscreen lab: a windscreen on its own (docs/windshield-rain.md). No train, no journey,
## no weather system: only what changes the water on the glass in the game, each under a key:
## the rain, the train's speed, the wind on the nose and across, its gusts, and the wipers.
## The glass, the drops (game/glass_drops.gd), the film and the wipers are the game's own
## (game/windshield_view.gd), taken from a cab model whose body is hidden.
##
##   godot --path . --resolution 1600x900 --script res://tools/windscreen_lab.gd -- \
##     [--model=wap7] [--rain=1] [--kmh=60] [--headwind=6] [--crosswind=0] [--gust=0.6] \
##     [--wipers=fast] [--night] [--body] [--seat] [--slow=1] [--seconds=0]
## (--slow=0.25 runs it at a quarter of the speed: slow motion in a film.)
## (--body shows the cab round the glass; --seat looks from the driver's seat, not the middle.)
##
## Keys: Up/Down speed (10 km/h)   R/F rain   W wipers   H/N wind on the nose   Left/Right
## crosswind   G/B gusts   T day/night   C the cab's body   D dry the glass   Space pause   Esc quit.
## To film it: add Godot's own `--write-movie <file.avi> --fixed-fps 30` before `--script` and
## `--seconds=<n>` after `--`; `--warm=<s>` runs that long before the film's first frame counts
## (the movie records from the start: cut it off afterwards).
const KEYS := "Up/Down speed   R/F rain   W wipers   H/N headwind   Left/Right crosswind   G/B gusts   T night   C cab   D dry   Space pause"

var hud: Label
var scenery: Node3D
var held := false
var gust_now := 0.0
var hidden: Array = []
var lab_t := 0.0

func _init() -> void:
	args.merge({kmh = 60.0, headwind = 0.0, gust = 0.5, seconds = 0.0, body = false, seat = false, slow = 1.0})
	args.rain = 1.0
	args.wipers = "fast"
	args.warm = 0.0

func _initialize() -> void:
	super._initialize()
	if args.view != "cab": args.view = "cab"
	args.speed = args.kmh / 3.6
	# Only the glass: the cab's body goes (its wipers stay).
	for mesh: MeshInstance3D in screen.model.find_children("*", "MeshInstance3D", true, false):
		if screen.is_ancestor_of(mesh) or _wiper_part(mesh): continue
		hidden.append(mesh)
	_show_body(args.body)
	Engine.time_scale = clampf(args.slow, 0.05, 1.0)
	# The whole glass in view, from the middle of the cab (--seat keeps the driver's eye).
	if args.seat:
		# The driver's seat, looking at the driver's own pane (the one nearest the eye).
		var frame: Transform3D = screen.model.global_transform * screen.glass.frame
		var eye_on_glass: Vector3 = frame.affine_inverse() * camera.global_position
		var best: Dictionary = {}
		for pane: Dictionary in screen.glass.get("panes", []):
			if best.is_empty() or absf((pane.x0 + pane.x1) * 0.5 - eye_on_glass.x) < absf((best.x0 + best.x1) * 0.5 - eye_on_glass.x): best = pane
		if not best.is_empty():
			camera.look_at(frame * Vector3((best.x0 + best.x1) * 0.5, (best.y0 + best.y1) * 0.5, 0.0), Vector3.UP)
			camera.fov = 62.0
	else:
		var frame: Transform3D = screen.model.global_transform * screen.glass.frame
		var centre := frame * Vector3(screen.glass.size.x * 0.5, screen.glass.size.y * 0.5, 0.0)
		var inward := frame.basis.z.normalized()
		if inward.dot(camera.global_position - centre) < 0.0: inward = -inward
		inward.y = 0.0
		camera.global_position = centre + inward.normalized() * 1.4
		camera.look_at(centre - inward.normalized() * 6.0, Vector3.UP)
		camera.fov = 60.0
	# The bench's standing lamps would stand still beside a moving train: the lab has its own line.
	var world: Node = camera.get_parent()
	for child in world.get_children():
		if child is OmniLight3D or (child is MeshInstance3D and child.mesh is SphereMesh): child.queue_free()
	scenery = Node3D.new()
	world.add_child(scenery)
	var sleeper := BoxMesh.new(); sleeper.size = Vector3(2.6, 0.16, 0.26)
	var sm := StandardMaterial3D.new(); sm.albedo_color = Color(0.42, 0.40, 0.37); sm.roughness = 0.9
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = sleeper; mm.instance_count = 500
	for k in 500: mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(0, 0.42, -k * 0.6)))
	var sleepers := MultiMeshInstance3D.new(); sleepers.multimesh = mm; sleepers.material_override = sm
	scenery.add_child(sleepers)
	for k in 10:
		for side in [-1.0, 1.0]:
			var mast := MeshInstance3D.new()
			var box := BoxMesh.new(); box.size = Vector3(0.25, 7.5, 0.25)
			mast.mesh = box
			var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.47, 0.48)
			mast.material_override = m
			mast.position = Vector3(side * 3.1, 3.75, -30.0 - k * 60.0)
			scenery.add_child(mast)
			var tree := MeshInstance3D.new()
			var crown := SphereMesh.new(); crown.radius = 3.5 + 1.5 * fposmod(k * 0.37 + side, 1.0); crown.height = crown.radius * 2.2
			tree.mesh = crown
			var tm := StandardMaterial3D.new(); tm.albedo_color = Color(0.10, 0.22, 0.09).lerp(Color(0.16, 0.26, 0.10), fposmod(k * 0.61, 1.0)); tm.roughness = 1.0
			tree.material_override = tm
			tree.position = Vector3(side * (11.0 + 6.0 * fposmod(k * 0.83 + side * 0.3, 1.0)), 5.0, -12.0 - k * 60.0 - 25.0 * fposmod(k * 0.29, 1.0))
			scenery.add_child(tree)
		# A lamp post now and then, for the lights seen through the water at night.
		if k % 2 == 0:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.66, 0.28) if k % 4 == 0 else Color(0.9, 0.95, 1.0)
			lamp.omni_range = 16.0
			lamp.position = Vector3(-5.5, 6.5, -45.0 - k * 60.0)
			lamp.set_meta("lab_lamp", true)
			scenery.add_child(lamp)
			var bulb := MeshInstance3D.new()
			var sphere := SphereMesh.new(); sphere.radius = 0.22; sphere.height = 0.44
			bulb.mesh = sphere
			var lm := StandardMaterial3D.new(); lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lm.albedo_color = lamp.light_color; lm.emission_enabled = true; lm.emission = lamp.light_color; lm.emission_energy_multiplier = 6.0
			bulb.material_override = lm
			bulb.position = lamp.position + Vector3(0, 0.3, 0)
			bulb.set_meta("lab_bulb", true)
			scenery.add_child(bulb)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	hud = Label.new()
	hud.position = Vector2(18, 14)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_color", Color(1, 1, 1))
	hud.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)
	_night(args.night)

## A mesh of the model's own wiper (it, or a node above it, is named for one).
func _wiper_part(node: Node) -> bool:
	var at := node
	while at != null and at != screen.model:
		var label := str(at.name).to_lower()
		if "wiper" in label or "blade" in label: return true
		at = at.get_parent()
	return false

func _show_body(on: bool) -> void:
	for mesh: MeshInstance3D in hidden: mesh.visible = on

func _night(on: bool) -> void:
	args.night = on
	for child in scenery.get_children():
		if child.has_meta("lab_lamp"): child.light_energy = 1.4 if on else 0.0
		if child.has_meta("lab_bulb"): child.visible = on

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed: return
	match event.physical_keycode:
		KEY_UP: args.kmh = minf(160.0, args.kmh + 10.0)
		KEY_DOWN: args.kmh = maxf(0.0, args.kmh - 10.0)
		KEY_R: args.rain = minf(1.0, args.rain + 0.1)
		KEY_F: args.rain = maxf(0.0, args.rain - 0.1)
		KEY_W: wipers.choice = Wipers.next_choice(wipers.choice)
		KEY_H: args.headwind = minf(25.0, args.headwind + 2.0)
		KEY_N: args.headwind = maxf(-25.0, args.headwind - 2.0)
		KEY_RIGHT: args.crosswind = minf(25.0, args.crosswind + 2.0)
		KEY_LEFT: args.crosswind = maxf(-25.0, args.crosswind - 2.0)
		KEY_G: args.gust = minf(1.0, args.gust + 0.1)
		KEY_B: args.gust = maxf(0.0, args.gust - 0.1)
		KEY_T: _night(not args.night)
		KEY_C: args.body = not args.body; _show_body(args.body)
		KEY_D: screen.dry_glass()
		KEY_SPACE: held = not held
		KEY_ESCAPE: quit()

func _process(delta: float) -> bool:
	if held: return false
	lab_t += delta
	args.speed = args.kmh / 3.6
	# Gusts as the game's weather gives them: a slow swell with quicker flurries on it, 0..1.
	gust_now = args.gust * clampf(0.5 + 0.35 * sin(lab_t * 0.55) + 0.25 * sin(lab_t * 1.7 + 1.3) + 0.15 * sin(lab_t * 4.1 + 0.4), 0.0, 1.0)
	var blow: float = 1.0 + gust_now * 0.6
	wipers.update(delta, args.rain, args.speed)
	screen.rain = args.rain
	screen.speed = args.speed
	screen.headwind = args.headwind * blow + gust_now * 5.0
	screen.crosswind = args.crosswind * blow
	screen.night = 1.0 if args.night else 0.0
	screen.spill = 0.6 if args.night else 0.0
	screen.wiper_sweep = Wipers.sweep(wipers.phase)
	screen.update(delta)
	# The line runs under the glass at the train's speed.
	for child in scenery.get_children():
		if child is MultiMeshInstance3D:
			child.position.z = fposmod(child.position.z + args.speed * delta, 0.6)
		else:
			child.position.z += args.speed * delta
			if child.position.z > 20.0: child.position.z -= 600.0
	var d = screen.drops
	var moving := 0
	if d != null: moving = Array(d.moving).slice(0, d.n).count(1)
	hud.text = "WINDSCREEN LAB   %s\nrain %.0f%%   speed %.0f km/h   wind on the nose %.0f m/s   across %.0f m/s   gusts %.0f%% (now %.0f%%)\nwipers %s   drops %d, moving %d   %s\n%s" % [
		args.model, args.rain * 100.0, args.kmh, screen.headwind, screen.crosswind, args.gust * 100.0, gust_now * 100.0,
		wipers.label() if wipers.has_method("label") else wipers.choice, d.n if d != null else 0, moving, "night" if args.night else "day", KEYS]
	if args.seconds > 0.0 and lab_t >= args.seconds:
		if d != null:
			var riding := 0
			for i in d.n: if d.ride[i] >= 0: riding += 1
			print("LAB after %.0f s: drops %d, riding the blades %d, loads %s, stats %s" % [lab_t, d.n, riding, str(screen.wiper_loads()), str(d.stats)])
		return true
	return false
