extends "res://tools/look.gd"
## tools/look.gd with views of a station's working life (game/platform_life.gd, docs/platform-life.md),
## and a stand-in train to set it going, for judging it where it is seen and in motion:
##   <godot> --path . --resolution 1600x900 --script res://tools/look_platform_life.gd -- --at=ERS --views=life-master@7 [options]
## life-<who>[.n]@<metres>[_<side>]   eye height on the platform, that far along it from the n-th
##            master | tea | snack | stroller | porter | waver | keeper | customer | dog | crow | pigeon | trolley |
##            stall | sleeper | moths | fan | hand (of the clock) of the station, looking at them
##            (side: metres towards the back of the platform, default 0.6; negative towards the track)
## --train=through|stand|arrive|depart|cycle   a stand-in train of boxes on that person's road:
##            runs through at --train-speed (m/s, default 22); stands; runs in and stops; stands 6 s
##            and pulls out; cycle = runs in, stands 30 s, pulls out
## --shots=<n> --every=<seconds>   n pictures that far apart (default 0.25 s) instead of one, saved as
##            contact sheets (life-<place>-<view>-sheet<k>.png, 4 x 3 frames each, --cell=<width>, default 400)
## --lead=<seconds>   let that much time pass before the first picture (default 0)
## --follow   the camera keeps its place beside the person as they walk
## --startle  every crow of the station goes up as the pictures begin
## --night    the master shows a lamp (with --time=22:00 for the dark)
## Prints LIFE lines: who is planned at the station, and the manager's cost (TRAIN_GAME_LIFE_STATS=1).
const Plan := preload("res://game/platform_life_plan.gd")
const Manager := preload("res://game/platform_life_manager.gd")
var _pending := {}
var _follow := {}
var _fake: Node3D

class StandIn extends Node3D:
	var tool
	var road := ""
	var s := 0.0
	var mode := "through"
	var code := ""
	var speed := 22.0
	var cars := 14
	var clock := 0.0
	var boxes: Array = []
	func _ready() -> void:
		var mesh := BoxMesh.new(); mesh.size = Vector3(3.2, 3.6, 21.4)
		for i in cars:
			var m := MeshInstance3D.new(); m.mesh = mesh
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(.55, .20, .12) if i == 0 else Color(.16, .30, .52)
			mat.roughness = .6
			m.material_override = mat
			add_child(m); boxes.append(m)
	## Metres past the place of the train's head at `t`, and its speed.
	func where(t: float) -> Vector2:
		var length := cars * 22.3
		match mode:
			"stand": return Vector2(length * .5, 0.0)
			"arrive", "cycle":
				# Runs in from 420 m back braking at 0.45 m/s2 to stand with its middle at the place.
				var stop := length * .5
				var from := -420.0
				var v0 := sqrt(2.0 * .45 * (stop - from))
				var t_stop := v0 / .45
				if t < t_stop: return Vector2(from + v0 * t - .225 * t * t, v0 - .45 * t)
				if mode == "arrive" or t < t_stop + 30.0: return Vector2(stop, 0.0)
				var u := t - t_stop - 30.0
				return Vector2(stop + .2 * u * u, .4 * u)
			"depart":
				if t < 6.0: return Vector2(length * .5, 0.0)
				return Vector2(length * .5 + .2 * (t - 6.0) * (t - 6.0), .4 * (t - 6.0))
		return Vector2(-520.0 + speed * t, speed)
	func _process(delta: float) -> void:
		clock += delta
		var at := where(clock)
		var origin: Vector3 = tool.wv.coordinate_origin
		var g = tool.world.graph
		for i in cars:
			var spot: Dictionary = tool._along(road, s, 1, at.x - 11.2 - i * 22.3)
			var p: Vector3 = g.position(spot.edge, spot.s) - origin
			var f: Vector3 = g.tangent(spot.edge, spot.s, spot.dir)
			(boxes[i] as Node3D).global_transform = Transform3D(Basis.looking_at(f), p + Vector3.UP * 2.6)
		# Running in to stop it is booked here; once it has stood, it is on its way to the next station.
		var booked: String = code if mode in ["arrive", "cycle"] and (at.y > 0.0 and at.x < cars * 22.3 * .5 - .5) else ""
		Manager.stand_ins = [[(boxes[0] as Node3D).global_position, (boxes[-1] as Node3D).global_position, at.y, booked, "STANDIN"]]

func _frame(place: Dictionary, view: String) -> bool:
	if not view.begins_with("life-"): return super(place, view)
	_pending = {place = place, view = view}
	if args.has("night"): Manager.override_night = 1
	return _aim(true)

func _aim(report: bool) -> bool:
	var place: Dictionary = _pending.place
	var view: String = _pending.view
	var g: TrackGraph = world.graph
	var what := view.trim_prefix("life-")
	var side := .6
	if what.count("_") > 0: side = what.get_slice("_", 1).to_float(); what = what.get_slice("_", 0)
	var away := 8.0
	if "@" in what: away = what.get_slice("@", 1).to_float(); what = what.get_slice("@", 0)
	var nth := 0
	if "." in what: nth = what.get_slice(".", 1).to_int(); what = what.get_slice(".", 0)
	var origin: Vector3 = wv.coordinate_origin
	for station: Dictionary in world.stations:
		if not station.platform_tracks.has(place.edge): continue
		var made: Dictionary = Plan.plan(world, station, origin)
		if report:
			var roles := {}
			for a: Dictionary in made.actors: roles[a.role] = roles.get(a.role, 0) + 1
			for e: Dictionary in made.extras: roles[e.kind] = roles.get(e.kind, 0) + 1
			print("LIFE %s: %s" % [station.code, roles])
		var found := []
		for a: Dictionary in made.actors:
			if a.role == what: found.append({at = a.path[-1] if what == "master" else a.path[a.path.size() / 2], road = a.road, s = a.s, out = a.out})
		for e: Dictionary in made.extras:
			if (e.kind == what and not (what == "crow" and e.get("pigeon", false))) or (what == "pigeon" and e.get("pigeon", false)): found.append({at = e.at, road = e.road, s = 0.0, out = Vector3.ZERO})
		if found.is_empty():
			printerr("LIFE no %s at %s" % [what, station.code])
			return false
		var who: Dictionary = found[clampi(nth, 0, found.size() - 1)]
		var near := _nearest(who.at + origin)
		var forward: Vector3 = g.tangent(who.road, near.s, 1)
		forward = Vector3(forward.x, 0, forward.z).normalized()
		var out: Vector3 = who.out
		if out == Vector3.ZERO:
			out = (who.at + origin - g.position(who.road, near.s)); out.y = 0; out = out.normalized()
		var eye: Vector3 = who.at - forward * away + out * side + Vector3.UP * 1.6
		# Things overhead (fans, the clock, crows on the ridge) are looked at from the platform.
		eye.y = minf(eye.y, g.position(who.road, near.s).y - origin.y + 1.26 + 1.6)
		lamp_car.visible = false
		cam.aim(eye, who.at + Vector3.UP * (1.15 if eye.y > who.at.y else 0.0))
		_follow = {code = str(station.code), role = what, nth = nth, offset = eye - who.at}
		if args.has("train") and str(args.train) != "none" and _fake == null:
			_fake = StandIn.new()
			_fake.tool = self
			_fake.road = who.road
			_fake.s = Bands_s(who.road, who.at + origin)
			_fake.mode = str(args.train)
			_fake.code = str(station.code)
			_fake.speed = float(args.get("train-speed", "22"))
			_fake.set_process(false)
			stage.add_child(_fake)
		return true
	printerr("LIFE no station at ", place.tag)
	return false

func Bands_s(road: String, point: Vector3) -> float:
	return preload("res://game/station_platform_bands.gd").closest_s(world.graph, road, point)

func _settle(first: bool) -> void:
	await super(first)
	if _pending.is_empty(): return
	# The scene's origin may have moved while the place loaded: aim again, then let the people be drawn.
	_aim(false)
	for i in 40: await process_frame
	if _fake != null:
		_fake.clock = 0.0
		_fake.set_process(true)
	var lead := float(args.get("lead", "0"))
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < lead * 1000.0: await process_frame
	if args.has("startle"):
		for node in root.find_children("PlatformLife", "", true, false):
			if node.built: node.startle(Time.get_ticks_msec() * .001)
	var shots := int(args.get("shots", "0"))
	if shots > 0:
		var every := float(args.get("every", ".25"))
		var cell := int(args.get("cell", "400"))
		var frames := []
		began = Time.get_ticks_msec()
		for i in shots:
			while Time.get_ticks_msec() - began < i * every * 1000.0:
				_track()
				await process_frame
			_track()
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.resize(cell, cell * image.get_height() / image.get_width(), Image.INTERPOLATE_BILINEAR)
			frames.append(image)
		var out: String = str(args.get("out", "res://.local/look"))
		var per := 12
		for k in ceili(frames.size() / float(per)):
			var first_image: Image = frames[0]
			var sheet := Image.create(cell * 4, first_image.get_height() * 3, false, first_image.get_format())
			for j in per:
				var index := k * per + j
				if index >= frames.size(): break
				sheet.blit_rect(frames[index], Rect2i(0, 0, cell, first_image.get_height()), Vector2i((j % 4) * cell, (j / 4) * first_image.get_height()))
			var file := "%s/life-%s-%s-sheet%d.png" % [out, _pending.place.tag, str(_pending.view).replace("@", ""), k]
			sheet.save_png(file)
			print("LIFE sheet -> ", ProjectSettings.globalize_path(file))
	_pending = {}

## --follow: the camera goes with the person looked at.
func _track() -> void:
	if not args.has("follow") or _follow.is_empty(): return
	for node in root.find_children("PlatformLife", "", true, false):
		if node.code != _follow.code or not node.built: continue
		var n := 0
		for a in node.actors:
			if a.role != _follow.role: continue
			if n == int(_follow.nth):
				var at: Vector3 = node.global_transform * a.pos
				cam.aim(at + _follow.offset, at + Vector3.UP * 1.15)
				return
			n += 1
