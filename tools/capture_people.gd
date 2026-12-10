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
## Motion, as contact sheets of consecutive frames (<shot>-sheet.png, 8 frames a row, and
## <shot>-<n>.png sixteen frames each at full size; --frames=64 --dt=0.0417):
## walkseq / walkseqfront  --person sets off, walks and stops; the camera goes with them and
##          the floor is marked every quarter metre, so a sliding foot shows against the marks
## idleseq  six people standing, a frame every --dt (use --dt=0.25 for the slow movements)
## seatseq  the seated six;  glanceseq  one head close through a glance (--dt=0.1)
## lodseq   a row of people as the camera backs away through both level-of-detail distances
## pairseq  people talking in pairs, fanning, looking at a watch (--dt=0.1)
const Figures := preload("res://game/passenger_figures.gd")
var out := "res://.local/people"
var shots := ["gallery", "close", "poses", "walk", "walksari", "walkfront", "seated", "lod"]
var time := 12.0
var person := "man_trousers"
var frames := 64
var cell := 200
var cell_cols := 8
var dt := 1.0 / 24.0
var stage: Node3D
var walker := {}
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment

func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--shots="): shots = Array(arg.trim_prefix("--shots=").split(","))
		if arg.begins_with("--time="): time = float(arg.trim_prefix("--time="))
		if arg.begins_with("--person="): person = arg.trim_prefix("--person=")
		if arg.begins_with("--cell="):
			cell = int(arg.trim_prefix("--cell="))
			cell_cols = 1600 / cell
		if arg.begins_with("--wears="):   # everybody of every figure in spectacles and a watch: --wears=1,1
			var w := arg.trim_prefix("--wears=").split_floats(",")
			for name in Figures.PEOPLE:
				for is_seated in [false, true]:
					if is_seated and Figures.PEOPLE.find(name) >= Figures.RIDERS: continue
					(Figures.figure(Figures.kind(name, is_seated)).material as ShaderMaterial).set_shader_parameter("wears", Vector4(w[0], w[1], w[2] if w.size() > 2 else 0.0, w[3] if w.size() > 3 else 0.0))
		if arg.begins_with("--frames="): frames = int(arg.trim_prefix("--frames="))
		if arg.begins_with("--dt="): dt = float(arg.trim_prefix("--dt="))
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
		if shot.ends_with("seq") or shot.ends_with("seqfront"):
			await sequence(shot)
			continue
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
func put(kind_name: String, level: int, at: Transform3D, data: Color, shadow := true) -> MultiMesh:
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
	return mm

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

# ---------------------------------------------------------------- motion sequences
## Calls <shot>_setup() once and <shot>_frame(index, seconds) for every frame; that returns
## the part of the picture worth keeping (Rect2i). Sheets of sixteen frames at 200 px a
## frame's width, and one sheet of them all at 160 px.
func sequence(shot: String) -> void:
	call(shot + "_setup")
	var cells: Array[Image] = []
	for f in frames:
		Figures.set_time(time + f * dt)
		var crop: Rect2i = call(shot + "_frame", f, f * dt)
		for i in (12 if f == 0 else 2): await process_frame
		await RenderingServer.frame_post_draw
		cells.append(root.get_texture().get_image().get_region(crop))
	for size in [[cell, cell_cols * 2, "-%d"], [160, frames, "-sheet"]]:
		var w: int = size[0]
		var h: int = int(w * float(cells[0].get_height()) / cells[0].get_width())
		var per: int = size[1]
		for start in range(0, frames, per):
			var count: int = mini(per, frames - start)
			var cols: int = mini(cell_cols if size[1] != frames else 10, count)
			var sheet := Image.create(cols * w, ceili(float(count) / cols) * h, false, Image.FORMAT_RGB8)
			for k in count:
				var cell: Image = cells[start + k].duplicate()
				cell.convert(Image.FORMAT_RGB8)
				cell.resize(w, h, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(cell, Rect2i(0, 0, w, h), Vector2i((k % cols) * w, (k / cols) * h))
			sheet.save_png(out + "/" + shot + (size[2] % (start / per) if size[1] != frames else size[2]) + ".png")
	print("PEOPLE ", shot, " ", frames, " frames")

func _marks() -> void:
	# The floor marked every quarter metre along X (every metre darker).
	for k in range(-40, 41):
		var mark := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(.012 if k % 4 else .03, .002, .9)
		mark.mesh = box
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(.15, .15, .15) if k % 4 else Color(.6, .1, .1)
		mark.material_override = m
		mark.position = Vector3(k * .25, .001, 0)
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mark)

func _walker_setup(who: String) -> void:
	_marks()
	var id := 5
	walker = {id = id, seed = Figures.seed_of(id), skirt = Figures.wears_skirt(who), x = -1.6, pace = 0.0, gait = {}, speed = 1.25,
		mm = put(Figures.kind(who, false), 0, facing(-1.6, 0, -PI * .5), Figures.custom(Figures.seed_of(id), 0, 0, 0))}

## Stands, sets off, walks, stops: the platform walkers' own rules (passenger_platform.gd).
func _walker_step(f: int, t: float) -> void:
	if f == 0: return
	var wanted: float = walker.speed if t > .25 and t < frames * dt - 1.0 else 0.0
	walker.pace = move_toward(walker.pace, wanted, dt * 2.2)
	var moved: float = walker.pace * dt
	walker.x += moved
	var g: Dictionary = Figures.stride(walker.gait, moved, walker.pace, dt, walker.seed, walker.skirt)
	walker.gait = g
	var figure: Dictionary = Figures.figure(Figures.kind(person, false))
	walker.mm.set_instance_transform(0, walker.at.call(walker.x) * figure.pose)
	walker.mm.set_instance_custom_data(0, Figures.custom(walker.seed, g.step, g.walk, g.cycles))

func walkseq_setup() -> void:
	_walker_setup(person)
	walker.at = func(x: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, -PI * .5), Vector3(x, 0, 0))

func walkseq_frame(f: int, t: float) -> Rect2i:
	_walker_step(f, t)
	look(Vector3(walker.x, 1.0, -6.0), Vector3(walker.x, .95, 0), 30)
	return Rect2i(800 - 210, 450 - 300, 420, 600)

func walkseqfront_setup() -> void:
	_walker_setup(person)
	walker.at = func(x: float) -> Transform3D: return Transform3D(Basis(), Vector3(0, 0, -x))

func walkseqfront_frame(f: int, t: float) -> Rect2i:
	_walker_step(f, t)
	look(Vector3(0, 1.0, -walker.x - 6.0), Vector3(0, .95, -walker.x), 30)
	return Rect2i(800 - 210, 450 - 300, 420, 600)

func idleseq_setup() -> void:
	for p in 6:
		put(Figures.kind(Figures.PEOPLE[[1, 3, 0, 4, 8, 6][p]], false), 0, facing((p - 2.5) * .8, 0), Figures.custom(Figures.seed_of(p * 37 + 3), 0, 0, 0))
	look(Vector3(0, 1.1, -6.4), Vector3(0, .9, 0), 44)

func idleseq_frame(_f: int, _t: float) -> Rect2i:
	return Rect2i(100, 150, 1400, 620)

func seatseq_setup() -> void:
	for p in Figures.RIDERS:
		put(Figures.kind(Figures.PEOPLE[p], true), 0, facing((p - 2.5) * .8, 0), Figures.custom(Figures.seed_of(p * 13 + 30), 0, 0, 0))
	look(Vector3(.6, 1.3, -4.6), Vector3(0, .75, 0), 44)

func seatseq_frame(_f: int, _t: float) -> Rect2i:
	return Rect2i(100, 200, 1400, 620)

## One head through a glance: the time starts just before this person's next look along the line.
func glanceseq_setup() -> void:
	var person_seed := Figures.seed_of(71)
	put(Figures.kind(person, false), 0, facing(0, 0), Figures.custom(person_seed, 0, 0, 0))
	var rx := fposmod(person_seed * 29.9 + .3, 1.0); var ry := fposmod(person_seed * 47.3 + .6, 1.0)
	var w := .11 + .09 * rx
	# sin(t w + ry TAU) reaches .93 at asin(.93).
	time = (asin(.93) - ry * TAU + TAU * 4.0) / w - 1.0
	look(Vector3(0, 1.55, -1.5), Vector3(0, 1.5, 0), 40)

func glanceseq_frame(_f: int, _t: float) -> Rect2i:
	return Rect2i(500, 100, 600, 700)

func lodseq_setup() -> void:
	walker = {levels = {}, nodes = []}
	for p in Figures.PEOPLE.size():
		var three := []
		for level in 3:
			var mm := put(Figures.kind(Figures.PEOPLE[p], false), level, facing((p - 4) * .8, 0), Figures.custom(Figures.seed_of(p * 37 + 3), 0, 0, 0))
			three.append(stage.get_child(stage.get_child_count() - 1))
		walker.nodes.append(three)

func lodseq_frame(f: int, _t: float) -> Rect2i:
	# Backing away from 21 to 29.5 m, then from 64 to 78 m (both level-of-detail distances are
	# crossed); the lens narrows to keep the people the same size.
	var half := frames / 2
	var d: float = lerpf(21.0, 29.5, float(f) / (half - 1)) if f < half else lerpf(64.0, 78.0, float(f - half) / (half - 1))
	for index in walker.nodes.size():
		var level := Figures.lod_for(d, walker.levels.get(index, -1))
		walker.levels[index] = level
		for k in 3: (walker.nodes[index][k] as Node3D).visible = k == mini(level, 2)
	look(Vector3(0, 1.5, -d), Vector3(0, .9, 0), rad_to_deg(2.0 * atan(4.2 / d)))
	return Rect2i(0, 250, 1600, 420)

## Two people talking, someone looking at a watch, someone fanning with a folded paper
## (standing and seated). Everybody has a watch and a paper here; the time starts just
## before the watch comes up.
func pairseq_setup() -> void:
	for name in Figures.PEOPLE:
		for is_seated in [false, true]:
			if is_seated and Figures.PEOPLE.find(name) >= Figures.RIDERS: continue
			(Figures.figure(Figures.kind(name, is_seated)).material as ShaderMaterial).set_shader_parameter("wears", Vector4(.3, 1, 1, .5))
	var Crowd = load("res://game/platform_crowd_view.gd")
	var spots := [[Vector3(-2.0, 0, 0), false, 2600, 0], [Vector3(-1.15, 0, .1), false, 3400, 3]]
	var pairs: Dictionary = Crowd.talkers(spots)
	for i in 2:
		var talk: Dictionary = pairs.get(i, {facing = Vector3.FORWARD, role = i + 1, phase = .3})
		put(Figures.kind(["man_mundu", "woman_sari"][i], false), 0, Transform3D(Basis.looking_at(talk.facing), spots[i][0]), Figures.custom(Figures.seed_of(41 + i * 9), 0, 0, talk.phase, 1.0, false, 0, talk.role))
	var person_seed := Figures.seed_of(71)
	put(Figures.kind("man_trousers", false), 0, facing(0, 0), Figures.custom((1.5 / 10.0 + 99.5) / 313.3, 0, 0, 0))
	put(Figures.kind("woman_churidar", false), 0, facing(.95, 0), Figures.custom((1.2 / 10.0 + 130.5) / 313.3, 0, 0, 0))
	put(Figures.kind("elder_mundu", true), 0, facing(1.9, 0), Figures.custom(.31, 0, 0, 0))
	put(Figures.kind("woman_sari", true), 0, facing(2.7, 0), Figures.custom(.47, 0, 0, 0))
	# The watcher is the man in trousers: his sin(t w + rnd.x TAU) reaches .972 at asin(.972).
	var ws: float = (1.5 / 10.0 + 99.5) / 313.3
	var w := .09 + .05 * fposmod(ws * 97.1 + .2, 1.0)
	time = (asin(.972) - fposmod(ws * 13.37 + .11, 1.0) * TAU + TAU * 6.0) / w - 1.2
	look(Vector3(.3, 1.35, -5.6), Vector3(.3, .95, 0), 44)

func pairseq_frame(_f: int, _t: float) -> Rect2i:
	return Rect2i(0, 130, 1600, 640)

## Faces close, as a neighbour in a coach sees them: --person and four others of that figure
## (faces), then the same from the side (facesside). Seeds differ: skin, spectacles, hair.
func _faces(yaw: float) -> void:
	for k in 5:
		put(Figures.kind(person, false), 0, facing((k - 2) * .42, 0, yaw), Figures.custom(Figures.seed_of(k * 7 + 2), 0, 0, 0))
	var h: float = Figures.figure(Figures.kind(person, false)).info.get("godot_max", [0, 1.7, 0])[1] - .12
	look(Vector3(0, h + .03, -2.6), Vector3(0, h - .06, 0), 30)

func faces() -> void:
	_faces(0.0)

func facesside() -> void:
	_faces(PI * .42)

## One head, as close as a neighbour leaning over (face1), and its hands (hands1).
func face1() -> void:
	put(Figures.kind(person, false), 0, facing(0, 0, .35), Figures.custom(Figures.seed_of(16), 0, 0, 0))
	var h: float = Figures.figure(Figures.kind(person, false)).info.get("godot_max", [0, 1.7, 0])[1] - .13
	look(Vector3(0, h + .02, -.75), Vector3(0, h, 0), 32)

func hands1() -> void:
	put(Figures.kind(person, false), 0, facing(0, 0, .5), Figures.custom((1.5 / 10.0 + 99.5) / 313.3, 0, 0, 0))
	var h: float = Figures.figure(Figures.kind(person, false)).info.get("godot_max", [0, 1.7, 0])[1] * .5
	look(Vector3(-.2, h + .15, -.9), Vector3(-.1, h, 0), 40)

## One person's trunk from a metre and a half, front and back (torso1): necklines, seams, what is carried.
func torso1() -> void:
	for k in 3:
		put(Figures.kind(person, false), 0, facing((k - 1) * .8, 0, [0.0, PI * .75, PI * 1.25][k]), Figures.custom((1.5 / 10.0 + 99.5 + k * 10.0) / 313.3, 0, 0, 0))
	var h: float = Figures.figure(Figures.kind(person, false)).info.get("godot_max", [0, 1.7, 0])[1] * .68
	look(Vector3(0, h + .1, -2.1), Vector3(0, h, 0), 40)

## In the rain: every standing figure (and two seated) with what they hold over their heads
## (game/weather_umbrellas.gd): each umbrella in its holder's own raised hand, over their own head.
func rain() -> void:
	var Umbrellas = load("res://game/weather_umbrellas.gd")
	var u: Node3D = Umbrellas.new()
	stage.add_child(u)
	Umbrellas.hurry = true
	var who := []
	for p in Figures.PEOPLE.size(): who.append([p, false, facing((p - 4) * 1.05, 0, .25)])
	who.append([3, true, facing(-1.6, 1.8)]); who.append([5, true, facing(1.6, 1.8)])
	var nu := 0; var nt := 0
	for round in 8:
		nu = 0; nt = 0
		for k in who.size():
			var id: int = 2000 + k * 1000          # everyone an umbrella (id % 1000 < 740)
			if k == 4 or k == 7: id += 800          # two with a towel
			var at: Transform3D = who[k][2]
			var res: Vector2i = u._hold(id, at.origin, atan2(at.basis.z.x, at.basis.z.z), 1.0, false, 1.0, who[k][1], nu, nt, who[k][0], id)
			nu = res.x; nt = res.y
	for k in who.size():
		var id: int = 2000 + k * 1000 + (800 if k == 4 or k == 7 else 0)
		put(Figures.kind(Figures.PEOPLE[who[k][0]], who[k][1]), 0, who[k][2], Figures.custom(Figures.seed_of(id), 0, 0, 0, 1.0, false, Figures.holding.get(id, 0)))
	u.umbrella_mm.buffer = u._ubuf; u.towel_mm.buffer = u._tbuf
	u.umbrella_mm.visible_instance_count = nu; u.towel_mm.visible_instance_count = nt
	for n in u.get_children(): n.visible = true
	look(Vector3(.6, 1.75, -7.4), Vector3(0, 1.05, .5), 44)

## One person's back from a metre (back1).
func back1() -> void:
	put(Figures.kind(person, false), 0, facing(0, 0, PI * .85), Figures.custom((1.5 / 10.0 + 99.5) / 313.3, 0, 0, 0))
	var h: float = Figures.figure(Figures.kind(person, false)).info.get("godot_max", [0, 1.7, 0])[1] * .76
	look(Vector3(0, h + .1, -1.0), Vector3(0, h, 0), 40)
