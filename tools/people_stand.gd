extends "res://tools/look_window.gd"
## The same people as they were and as they are, side by side in the game's own light (docs/people.md "The new people").
## Left the old figure, right the new one, at 1.5, 5 and 30 m, in five lights: in a coach by day and at night, on the
## platform at noon (open sky), at dusk and under a lamp at night (under the shed); and a neighbour in profile as one sees
## them from the next seat. One command, about a minute and a half, drawn at 4K:
##   bash D:/ClaudeWS/tg-work/pic.sh <you> <godot> --path . --resolution 3840x2160 --script res://tools/people_stand.gd -- [options]
## Options:
##   --pairs=<old>:<head>+<outfit>[;...]   who (default PAIRS below): an old figure (passenger_figures.gd PEOPLE; "none") and a new
##                      person made of two pieces of assets/models/passengers/. A piece that is not there yet is left out.
##   --level=1      everybody's mesh, --fit-level=1 the clothes' alone (0 full, 1 near, 2 far)
##   --swap        in the coach: the new one on the old one's seat and the other way round
##   --only=coach_day,coach_night,side_day,side_night,noon,dusk,lamp,lamp_back (the lamp behind them)    some of the lights     --metres=1.5,5,30   some of the distances
##   --id=<n>           which passenger (seed: skin, colours, pose, what they wear); default 5
##   --pose=<set>       a set of poses of tools/blender/people/poses.py (default the usual way of standing, sit_quiet)
##   --turn=<degrees>   turned from facing the camera (default 20), --face: nearer, heads only (.75 m)
##   --level=0|1|2|4    this level of detail instead of the one the game takes at that distance
##   --row              several of the new people beside each other instead of the pairs: --pairs=none:a+b;none:c+d...
##   --stride=1.2        with --row: walking at that speed, each a part of a step further (four times the same pair: one step); --apart=<m>
##   --behind           (coach) the new person from the seat behind them
##   --alone            each new person by themselves in the middle of the picture (heads: --face --metres=.6 --turn=180)
##   --out=<folder>     default res://.local/stand: single pictures (4K), sheet.jpg with them all, close.jpg heads and hands
##                      at 1.5 m as they are in a 4K picture (one pixel for one)
## With --at=<CODE>, --stock=, --coach= elsewhere (tools/look_window.gd). In a coach: seated people, otherwise standing ones.
const PAIRS := "woman_sari:head_w01+fit_sari01;man_mundu:head_m01+fit_shirt_mundu01;woman_churidar:head_w02+fit_churidar01"
const LIGHTS := {coach_day = "12.00", coach_night = "21.00", side_day = "12.00", side_night = "21.00", noon = "12.00", dusk = "18.22", lamp = "21.30", lamp_back = "21.30"}
const Figures := preload("res://game/passenger_figures.gd")
const People := preload("res://game/passenger_people.gd")
var _pairs := []
var _pair := {}
var _light := ""
var _metres := 1.5
var _shown: Array[Node] = []
var _pictures := {}       # "light metres pair" -> Image
var _bench := -1

func _initialize() -> void:
	var given := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"): given[a.get_slice("=", 0).trim_prefix("--")] = a.substr(a.find("=") + 1) if "=" in a else true
	args = {at = "ERS", stock = "icf", rake = "passenger", coach = "icf_2s", aa = true, out = "res://.local/stand", settle = "30", time = "12:00"}
	args.merge(given, true)
	for text: String in str(args.get("pairs", PAIRS)).split(";", false):
		var fresh := text.get_slice(":", 1) if ":" in text else ""
		_pairs.append({old = text.get_slice(":", 0), head = fresh.get_slice("+", 0), outfit = fresh.get_slice("+", 1) if "+" in fresh else ""})
	var views := []
	var lights: Array = Array(str(args.only).split(",")) if args.has("only") else LIGHTS.keys()
	var metres: Array = Array(str(args.metres).split(",")) if args.has("metres") else [".75"] if args.has("face") else ["1.5", "5", "30"]
	for light: String in lights:
		for p in ([0] if args.has("row") else range(_pairs.size())):
			for m: String in (["1", "2"] if light.begins_with("side") else metres):
				if light.begins_with("coach") and m.to_float() > 12.0: continue
				views.append("st_%s_%s_%d" % [light, m, p])
	args.views = ",".join(views)
	super._initialize()

func _crowd() -> void:
	preload("res://game/platform_crowd_view.gd").enabled = args.has("crowd")

func _frame(place: Dictionary, name: String) -> bool:
	if not name.begins_with("st_"): return super._frame(place, name)
	_crowd()
	if view == null: _make(place)
	_people()
	var parts := name.trim_prefix("st_").rsplit("_", true, 2)
	_light = parts[0]; _metres = parts[1].to_float(); _pair = _pairs[parts[2].to_int()]
	_view_now = name; _tag_now = "stand"
	lamp_car.visible = false
	args["states"] = "now:0,0,0,0,clear,clear@" + str(LIGHTS[_light])
	# (The shaders read the hour from the states: the ground stays dry.)
	for node in _shown: node.queue_free()
	_shown.clear()
	if _light.begins_with("side"): return _beside()
	return _in_coach() if _light.begins_with("coach") else _on_platform(place)

## The one, then the other, from the next seat: their profile, as one sees a neighbour on turning the head.
func _beside() -> bool:
	var k := int(_metres) - 1
	_metres = 1.5
	_in_coach()
	var seats: Array = view.specs[_car].passengers; var car: Transform3D = view.cars[_car].global_transform
	var s: Dictionary = seats[_bench + k]; var other: Dictionary = seats[_bench + 1 - k]
	for node in _shown:
		if int(node.get_meta("who")) != k: node.visible = false
	var at := Vector3(s.position[0], s.position[1], s.position[2]); var from := Vector3(other.position[0], other.position[1], other.position[2])
	var forward := Vector3(s.forward[0], 0, s.forward[2]).normalized()
	_aim(car * (from + (from - at).normalized() * .12 + forward * .12 + Vector3(0, 1.17, 0)), car * (at + forward * .04 + Vector3(0, .98, 0)))
	cam.fov = 58
	return true

## Two seats beside each other whose people look at the camera, and the camera before them.
func _in_coach() -> bool:
	var seats: Array = view.specs[_car].passengers
	var car: Transform3D = view.cars[_car].global_transform
	if _bench < 0:
		var best := INF
		for i in seats.size() - 1:
			var a: Dictionary = seats[i]; var b: Dictionary = seats[i + 1]
			var pa := Vector3(a.position[0], a.position[1], a.position[2]); var pb := Vector3(b.position[0], b.position[1], b.position[2])
			var f := Vector3(a.forward[0], 0, a.forward[2]).normalized()
			if absf(pa.z - pb.z) > .1 or absf(pa.x - pb.x) > .7 or f.dot(Vector3(b.forward[0], 0, b.forward[2]).normalized()) < .9: continue
			# The pair nearest the aisle, in the middle of the car, with as much coach before it as the far picture needs.
			var ahead := pa.z + f.z * 5.5
			var worth := absf((pa.x + pb.x) * .5) * 2.0 + absf(pa.z) * .1 + (0.0 if absf(ahead) < 9.0 else 50.0)
			if worth < best: best = worth; _bench = i
		print("STAND seats %d and %d of %s" % [_bench, _bench + 1, view.formation[_car].model])
	view.set_cab_view(false); view.passenger_seat = false; view.passenger_coach = _car
	view.set_passenger_view(true); play.cam.mode = 2
	var middle := Vector3.ZERO; var forward := Vector3.ZERO; var own := Vector3.ZERO
	for k in 2:
		var s: Dictionary = seats[_bench + k]
		play.train.passengers.cars[_car].seats[_bench + k] = -1
		var at := Vector3(s.position[0], s.position[1], s.position[2])
		forward = Vector3(s.forward[0], 0, s.forward[2]).normalized()
		middle += at * .5
		if k == (0 if args.has("swap") else 1): own = at
		_put(1 - k if args.has("swap") else k, Transform3D(Basis.looking_at(forward), at), true, 0.0, view.cars[_car], _bench + k)
	# Whoever sits between the camera and them, up to the far picture's place, is not there.
	for i in seats.size():
		var at := Vector3(seats[i].position[0], 0, seats[i].position[2])
		var ahead := (at - middle).dot(forward)
		if i != _bench and i != _bench + 1 and ahead > (-1.3 if args.has("behind") else -.3) and ahead < _metres + .4 and (_metres < 3.0 or absf(at.x) < 1.0): play.train.passengers.cars[_car].seats[i] = -1
	var eye := middle + forward * _metres + Vector3(0, 1.2, 0)
	if _metres > 3.0: eye.x *= .1; eye.y += .25
	var target := middle + Vector3(0, 1.08 if args.has("face") else .98 if _metres < 3.0 else .9, 0)
	if args.has("behind"):      # what the one in the next row sees of the new person
		eye = own - forward * _metres + Vector3(0, 1.32, 0); target = own + forward * .05 + Vector3(0, 1.12, 0)
	_aim(car * eye, car * target)
	return true

var _spots := {}
func _on_platform(place: Dictionary) -> bool:
	var Plan := preload("res://game/platform_crowd_plan.gd")
	var Bands := preload("res://game/station_platform_bands.gd")
	var Umbrellas := preload("res://game/weather_umbrellas.gd")
	view.set_cab_view(false); view.set_passenger_view(false); play.cam.mode = 0
	var under := _light != "noon"
	if not _spots.has(under):
		var station := {}
		for s: Dictionary in world.stations:
			if s.platform_tracks.has(place.edge): station = s
		var road: String = place.edge
		if station.is_empty():
			for s: Dictionary in world.stations:
				if s.get("code", "") == place.tag: station = s; road = Plan.plan(world.graph, s).keys()[0]
		var face: Dictionary = Bands.face(station, road)
		var across: float = 2.02 + float(face.platform_width) * .3
		var length: float = world.graph.edges[road].length
		var found := -1.0; var from: float = clampf(place.s, 60.0, length - 60.0)
		for step in 60:
			for way in [1.0, -1.0]:
				var s: float = from + way * step * 6.0
				if s < 40.0 or s > length - 40.0: continue
				var good := true
				for d in [0.0, 12.0, -12.0]:
					if Umbrellas.covered(world.graph, station, road, s + d, across) != under: good = false
				if good: found = s; break
			if found >= 0.0: break
		if found < 0.0: print("STAND no such place on %s" % road); found = from
		_spots[under] = [road, found, across, float(face.platform_side)]
	var spot: Array = _spots[under]
	var forward: Vector3 = world.graph.tangent(spot[0], spot[1], 1); forward.y = 0; forward = forward.normalized()
	var out: Vector3 = forward.cross(Vector3.UP) * spot[3]
	var ground: Vector3 = world.graph.position(spot[0], spot[1]) + out * spot[2] + Vector3.UP * 1.27 - wv.coordinate_origin
	if _light == "lamp_back":
		# Two and a half metres on from the nearest lamp, their backs to it.
		var best: Light3D = null
		for lamp: Light3D in root.find_children("*", "Light3D", true, false):
			if lamp is DirectionalLight3D or not lamp.is_visible_in_tree() or lamp.light_energy < .05 or lamp.global_position.y < ground.y + 2.0: continue
			if best == null or lamp.global_position.distance_to(ground) < best.global_position.distance_to(ground): best = lamp
		if best != null:
			print("STAND the lamp behind them: %s, %s, %.1f m up, range %.1f, energy %.2f" % [best.name, best.get_class(), best.global_position.y - ground.y, best.get_param(Light3D.PARAM_RANGE), best.light_energy])
			ground += forward * ((best.global_position - ground).dot(forward) - 2.5)
	var right := forward.cross(Vector3.UP)
	for k in 2:
		_put(k, Transform3D(Basis.looking_at(-forward), ground + right * (-.36 if k == 0 else .36)), false, 65536.0 if under else 128.0, null)
	var eye := ground - forward * _metres + Vector3.UP * (1.55 if _metres < 20.0 else 1.7)
	var target := ground + Vector3.UP * (1.5 if args.has("face") else 1.22 if _metres < 3.0 else .95)
	_aim(eye, target)
	return true

func _aim(eye: Vector3, target: Vector3) -> void:
	cam.near = .05; cam.fov = float(args.get("fov", "36" if args.has("face") else "52"))
	cam.global_transform = Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)

## k = 0 the old figure, 1 the new one, standing or sitting at `at` (in `parent`'s frame, or the world's).
func _put(k: int, at: Transform3D, seated: bool, flags: float, parent: Node3D, seat := -1) -> void:
	var id := int(str(args.get("id", "5")))
	var people := [_pair]
	if args.has("alone") and k == 0: return
	if args.has("row"):
		if k == 0: return
		people = _pairs
	for i in people.size():
		var pair: Dictionary = people[i]
		var place := at * Transform3D(Basis(Vector3.UP, deg_to_rad(float(args.get("turn", "20")) * (1.0 if not seated else 0.0))), Vector3.ZERO)
		if args.has("alone"): place.origin += at.basis.x * .36
		if args.has("row"): place.origin += at.basis.x * ((i - (people.size() - 1) * .5) * -float(str(args.get("apart", ".62"))) + .36)
		var level := int(str(args.level)) if args.has("level") else Figures.lod_for(_metres, -1, k == 1)
		var data := Figures.custom(Figures.seed_of(id + i * 7), 0, 0, 0); data.a += flags
		if args.has("stride") and not seated:
			# One person's step, a moment further for each in the row.
			var own := Figures.seed_of(id); var skirt := bool(People.info(pair.outfit).get("skirted", false))
			data = Figures.custom(own, Figures.step_length(float(str(args.stride)), own, skirt), 1.0, float(i) / people.size()); data.a += flags
		if seated and k == 1:
			# As the crowd does it (passenger_people.gd sitting()): on the cushion, the feet on the floor.
			var fits: Dictionary = People.Motion.seat(view.formation[_car].model, seat)
			data.g = People.Motion.told(str(args.get("pose", "sit_quiet")), fits.get("feet", 0.0)); place = place * fits.place
		elif args.has("pose"): data.g = People.Motion.told(str(args.pose))
		var drawn := []      # [mesh, transform]
		if k == 0:
			if pair.old == "none" or (seated and Figures.PEOPLE.find(pair.old) >= Figures.RIDERS): continue
			var f: Dictionary = Figures.figure(Figures.kind(pair.old, seated))
			drawn.append([f.meshes[level], place * f.pose, f.meshes[2], null])
		else:
			drawn = _new_person(pair, seated, place, level)
		for d: Array in drawn:
			for shadow in 2:
				if shadow == 1 and (seated or d[2] == null): continue   # (nobody seated casts one in the game, nor does loose hair)
				var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true
				mm.mesh = d[2] if shadow == 1 else d[0]; mm.instance_count = 1
				mm.set_instance_transform(0, d[1]); mm.set_instance_custom_data(0, data)
				var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.layers = 3; node.material_override = d[4] if shadow == 1 and d.size() > 4 else d[3]
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow == 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				(parent if parent != null else stage).add_child(node)
				node.set_meta("who", k)
				node.set_meta("place", (parent.global_transform if parent != null else Transform3D.IDENTITY) * place)
				_shown.append(node)

## The two pieces of a new person at that level: [mesh, where, mesh of the shadow] each.
func _new_person(pair: Dictionary, seated: bool, place: Transform3D, level: int) -> Array:
	var out := []
	if level == Figures.FAR:
		var one: Dictionary = Figures.figure(People.whole([pair.head, pair.outfit + ("_sit" if seated else "")]))
		if not one.is_empty(): return [[one.meshes[0], place * one.pose, null, one.material, null]]
		level = 2
	if seated and pair.outfit != "" and not People.exists(pair.outfit + "_sit"): print("STAND no seated cut of ", pair.outfit); return out
	for name: String in People.with_cut([pair.head]) + [pair.outfit]:
		if seated and (name.begins_with("head_") or People.exists(name + "_sit")): name += "_sit"
		if not name.contains("_cut") and not People.exists(name.trim_suffix("_sit")):
			if name != "": print("STAND no piece ", name)
			continue
		var f: Dictionary = People.piece(name)
		if level > f.get("last", 9): continue
		if name.begins_with("fit_") and args.has("fit-level"): level = int(str(args["fit-level"]))
		out.append([f.meshes[level], place * f.pose, f.meshes[-1] if not f.has("last") else null, f.material, f.get("shadow")])
	Figures.set_time(12.0)
	return out

func _settle(first: bool) -> void:
	await super._settle(first)
	if not _view_now.begins_with("st_"): return
	await RenderingServer.frame_post_draw
	_pictures[_view_now] = root.get_texture().get_image()
	if is_equal_approx(_metres, 1.5) and not _light.begins_with("side"): _close_up()
	if _pictures.size() == str(args.views).split(",").size(): _sheet()

## Head and hands of each of the two, cut out of the picture one pixel for one.
var _closes := []
func _close_up() -> void:
	var image: Image = _pictures[_view_now]; var row := []
	for k in 2:
		var node: Node3D = null
		for n in _shown:
			if int(n.get_meta("who")) == k and node == null: node = n
		for part in 2:
			if node == null: continue
			var seated := _light.begins_with("coach")
			var place: Transform3D = node.get_meta("place")
			var p := place * (Vector3(0, 1.16 if seated else 1.52, -.05) if part == 0 else (Vector3(0, .62, -.35) if seated else Vector3(0, .86, -.05)))
			var at := cam.unproject_position(p) * Vector2(image.get_size()) / Vector2(root.get_visible_rect().size)
			var side := int(image.get_height() * (.36 if part == 0 else .30))
			var box := Rect2i(Vector2i(at) - Vector2i(side, side) / 2, Vector2i(side, side)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
			if box.has_area():
				var cut := image.get_region(box); cut.convert(Image.FORMAT_RGB8); row.append(cut)
	_closes.append(row)

## All pictures on one sheet: a row for each light and pair, the near picture whole, the far ones cut out and enlarged.
func _sheet() -> void:
	const H := 540
	var rows := {}
	for name: String in str(args.views).split(","):
		if not _pictures.has(name): continue
		var p := name.trim_prefix("st_").rsplit("_", true, 2)
		var key := p[0] + p[2]
		if not rows.has(key): rows[key] = []
		var image: Image = _pictures[name].duplicate(); image.convert(Image.FORMAT_RGB8)
		var size := image.get_size(); var m := p[1].to_float()
		# What is worth seeing: 1.9 m high beyond two metres.
		if m > 2.0:
			var h := int(size.y * minf(1.0, 2.3 / (2.0 * m * tan(deg_to_rad(cam.fov * .5)))))
			image = image.get_region(Rect2i(size.x / 2 - h * 2 / 3, size.y / 2 - h / 2, h * 4 / 3, h))
		elif p[0].begins_with("side"): image = image.get_region(Rect2i(size.x / 5, 0, size.x * 3 / 5, size.y))
		image.resize(int(H * float(image.get_width()) / image.get_height()), H, Image.INTERPOLATE_CUBIC if m > 20.0 else Image.INTERPOLATE_LANCZOS)
		rows[key].append(image)
	_tile(rows.values(), "sheet")
	if not _closes.is_empty(): _tile(_closes, "close")

func _tile(rows: Array, name: String) -> void:
	var width := 0; var height := 0
	for row: Array in rows:
		width = maxi(width, row.reduce(func(a, i): return a + i.get_width() + 6, 0)); height += row.reduce(func(a, i): return maxi(a, i.get_height()), 0) + 6
	var sheet := Image.create(width, height, false, Image.FORMAT_RGB8)
	var y := 0
	for row: Array in rows:
		var x := 0
		for image: Image in row:
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(x, y)); x += image.get_width() + 6
		y += row.reduce(func(a, i): return maxi(a, i.get_height()), 0) + 6
	var file := "%s/%s.jpg" % [str(args.out), name]
	sheet.save_jpg(file, .92)
	print("STAND -> ", ProjectSettings.globalize_path(file))
