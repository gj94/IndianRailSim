extends SceneTree
## The people on a bare floor, for judging figures, poses, colours, the walk and the
## reduced meshes without building the railway (a few seconds; windowed).
##   <godot> --path . --resolution 1600x900 --script res://tools/capture_people.gd -- [--out=res://.local/people] [--shots=gallery,close,walk,seated,lod,night] [--time=12.0] [--person=man_trousers]
## gallery  every standing figure, five different people of each (poses, colours, heights)
## close    three people from two metres
## walk     one person at eight moments of a stride, moved on by the distance walked: a
##          foot on the ground must stay on its spot from one figure to the next
## walksari / walkfront  the same in a sari / from the front
## poses    every way of standing, front and back
## seated   the seated figures
## lod      full, mid and low mesh side by side
## night    the gallery under one lamp
## heads / headsprofile / headsseated  heads and hands close: all nine standing, front and
##          profile; the seated six in profile, the second row dozing
const Figures := preload("res://game/passenger_figures.gd")
var out := "res://.local/people"
var shots := ["gallery", "close", "poses", "walk", "walksari", "walkfront", "seated", "lod"]
var time := 12.0
var person := "man_trousers"
var stage: Node3D
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment

func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--shots="): shots = Array(arg.trim_prefix("--shots=").split(","))
		if arg.begins_with("--time="): time = float(arg.trim_prefix("--time="))
		if arg.begins_with("--person="): person = arg.trim_prefix("--person=")
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var world := Node3D.new()
	root.add_child(world)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	floor_mesh.mesh = plane
	var paving := StandardMaterial3D.new()
	paving.albedo_color = Color(.46, .45, .43)
	paving.roughness = .9
	floor_mesh.material_override = paving
	world.add_child(floor_mesh)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.6
	sun.directional_shadow_max_distance = 40
	world.add_child(sun)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	world.add_child(we)
	cam = Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	stage = Node3D.new()
	world.add_child(stage)
	Figures.game_clock = true
	for shot: String in shots:
		for child in stage.get_children(): child.free()
		sun.light_energy = 1.6
		env.background_energy_multiplier = 1.0
		env.ambient_light_energy = 1.0
		call(shot)
		Figures.set_time(time)
		for i in 12: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/" + shot + ".png")
		print("PEOPLE ", shot)
	quit()

func look(eye: Vector3, target: Vector3, fov := 40.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(eye, target)

## One person: `data` as Figures.custom().
func put(kind_name: String, level: int, at: Transform3D, data: Color, shadow := true) -> void:
	var figure: Dictionary = Figures.figure(kind_name)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = figure.meshes[level]
	mm.instance_count = 1
	mm.set_instance_transform(0, at * figure.pose)
	mm.set_instance_custom_data(0, data)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(node)

func facing(x: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z))

func gallery() -> void:
	for p in Figures.PEOPLE.size():
		for k in 5:
			var id := p * 37 + k * 11 + 3
			put(Figures.kind(Figures.PEOPLE[p], false), 0, facing((p - 4) * 1.0, k * 1.7), Figures.custom(Figures.seed_of(id), 0, 0, 0))
	look(Vector3(1.2, 3.4, -6.6), Vector3(0, .8, 2.6), 46)

func night() -> void:
	gallery()
	sun.light_energy = .02
	env.background_energy_multiplier = .03
	env.ambient_light_energy = .05
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, 5.5, 1)
	lamp.rotation_degrees = Vector3(-90, 0, 0)
	lamp.spot_range = 14
	lamp.spot_angle = 62
	lamp.light_energy = 9
	lamp.light_color = Color(1, .93, .8)
	lamp.shadow_enabled = true
	stage.add_child(lamp)

func close() -> void:
	var names := [person, "woman_sari", "elder_mundu"]
	for i in 3:
		put(Figures.kind(names[i], false), 0, facing((i - 1) * .75, 0, (i - 1) * -.25), Figures.custom(Figures.seed_of(71 + i * 5), 0, 0, 0))
	look(Vector3(.3, 1.45, -2.3), Vector3(0, 1.2, 0), 50)

## Six moments of one stride, left to right; the figure walks towards +X (side) or the camera.
func _stride(who: String, side_view: bool) -> void:
	var skirt := Figures.wears_skirt(who)
	var person_seed := Figures.seed_of(5)
	var step := Figures.step_length(1.25, person_seed, skirt)
	for k in 6:
		# Each figure is one cycle and a sixth further on than the one before.
		var cycles := k * (1.0 + 1.0 / 6.0)
		var walked := cycles * 2.0 * step
		var at := Transform3D(Basis(Vector3.UP, -PI * .5), Vector3(walked - 5.8 * step if side_view else (k - 2.5) * .9, 0, 0))
		if not side_view: at.basis = Basis()
		# custom() adds the seed to the phase; take it off so the row starts at heel strike.
		put(Figures.kind(who, false), 0, at, Figures.custom(person_seed, step, 1.0, cycles - person_seed))
	if side_view: look(Vector3(0, 1.0, -7.6), Vector3(0, .85, 0), 32)
	else: look(Vector3(0, 1.3, -6.0), Vector3(0, .85, 0), 40)

func walk() -> void:
	_stride(person, true)

func walksari() -> void:
	_stride("woman_sari", true)

func walkfront() -> void:
	_stride(person, false)

## Every way of standing, from the front and (second row) from behind:
## loose, hands behind, hands in front, left hand on hip, right hand on hip, arms folded.
func poses() -> void:
	var ways := [1.5, 4.2, 5.6, 7.0, 8.2, 9.4]
	for k in ways.size():
		# The shader takes the way of standing from fract(seed * 313.3 + .5) * 10.
		var person_seed: float = (ways[k] / 10.0 + 99.5) / 313.3
		for row in 2:
			put(Figures.kind(person, false), 0, facing((k - 2.5) * .95, row * 2.2, row * PI), Figures.custom(person_seed, 0, 0, 0))
	look(Vector3(.8, 2.3, -5.4), Vector3(0, .95, .9), 40)

## Heads and hands of all nine figures from the front; headsprofile the same in profile.
func _heads(yaw: float) -> void:
	for p in Figures.PEOPLE.size():
		put(Figures.kind(Figures.PEOPLE[p], false), 0, facing((p - 4) * .5, 0, yaw), Figures.custom(Figures.seed_of(p * 37 + 3), 0, 0, 0))
	look(Vector3(0, 1.3, -4.2), Vector3(0, 1.2, 0), 34)

func heads() -> void:
	_heads(0.0)

func headsprofile() -> void:
	_heads(PI * .5)

## The seated figures in profile; the second row dozes (head pitched half a radian).
func headsseated() -> void:
	for p in Figures.RIDERS:
		for row in 2:
			var person_seed: float = (((.95 if row == 1 else .3) + 99.5) / 313.3) + p * 10.0 / 313.3
			put(Figures.kind(Figures.PEOPLE[p], true), 0, facing((p - 2.5) * .8, row * 1.5, PI * .5), Figures.custom(fposmod(person_seed, 1.0), 0, 0, 0))
	look(Vector3(0, 1.5, -4.2), Vector3(0, .95, .6), 40)

func seated() -> void:
	for p in Figures.RIDERS:
		for k in 2:
			put(Figures.kind(Figures.PEOPLE[p], true), 0, facing((p - 2.5) * .8, k * 1.4), Figures.custom(Figures.seed_of(p * 13 + k * 29 + 1), 0, 0, 0))
	look(Vector3(1.2, 1.7, -4.6), Vector3(0, .7, .5), 40)

func lod() -> void:
	var names := [person, "woman_sari", "school_boy"]
	for i in 3:
		for level in 3:
			put(Figures.kind(names[i], false), level, facing((i - 1) * 2.4 + (level - 1) * .7, 0), Figures.custom(Figures.seed_of(9 + i), 0, 0, 0))
	look(Vector3(0, 1.3, -6.2), Vector3(0, .9, 0), 40)
