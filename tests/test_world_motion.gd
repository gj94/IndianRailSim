extends RefCounted
## World motion (docs/world-motion.md): wind fronts, palms, the train's slipstream, cloth,
## smoke and living lights are vertex and fragment work behind one material uniform that is
## 0 by default, and one small node feeds the slipstream. Presentation only.
const WorldMotion := preload("res://game/world_motion.gd")
const INC := "res://game/shaders/world_motion.gdshaderinc"
const USERS := ["res://game/shaders/scenery_frond.gdshader", "res://game/shaders/scenery_palette.gdshader",
	"res://game/shaders/scenery_foliage.gdshader", "res://game/shaders/verge_growth.gdshader", "res://game/shaders/scenery_scanned_leaf.gdshader", "res://game/shaders/scenery_sway.gdshader", "res://game/shaders/kerala_paddy.gdshader", "res://game/shaders/world_motion_lamps.gdshader", "res://game/shaders/world_motion_mist.gdshader",
	"res://game/shaders/scenery_architecture.gdshader", "res://game/shaders/night_window.gdshader",
	"res://game/shaders/world_motion_cloth.gdshader", "res://game/shaders/world_motion_smoke.gdshader"]

static func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path).replace("\r", "")

func test_nothing_moves_unless_a_material_opts_in():
	var inc := _text(INC)
	if not inc.contains("uniform float world_motion = 0.0;"): return "world_motion is not 0 by default in the include"
	if not _text("res://game/shaders/scenery_impostor.gdshaderinc").contains("uniform float world_motion = 0.0;"): return "world_motion is not 0 by default on billboards"
	# Every function that moves or changes something answers to the switch.
	var fn := RegEx.create_from_string("\\n(?:vec3|float) (wm_(?:wave_bend|crown|plant|slipstream_at|palm|cloth_hang|cloth_flag|cloth_stream|window_on|window_light))\\(")
	var found := fn.search_all(inc)
	if found.size() != 10: return "expected 10 switched functions in the include, found %d" % found.size()
	for m in found:
		var start := m.get_start()
		var body := inc.substr(start, inc.find("\n}\n", start) - start)
		if not body.contains("world_motion <= 0.0"): return "%s() does not stop when world_motion is 0" % m.get_string(1)
	for path: String in USERS:
		if not _text(path).contains("#include \"res://game/shaders/world_motion.gdshaderinc\""): return "%s does not include the world motion functions" % path
	return true

func test_rates_are_whole_tenths_of_the_wind_phase():
	# weather_driver.gd wraps the phase at 1000 turns: only multiples of 0.1 stay seamless.
	var inc := _text(INC)
	var rate := RegEx.create_from_string("(?:l_ph|l_w\\.w) \\* ([0-9.]+)")
	var seen := 0
	for m in rate.search_all(inc):
		var value := float(m.get_string(1)) * 10.0
		seen += 1
		if absf(value - roundf(value)) > .0001: return "phase rate %s is not a multiple of 0.1" % m.get_string(1)
	return true if seen >= 12 else "only %d phase rates found" % seen

func test_leaflets_and_midribs_share_the_palm_motion():
	var call := "wm_palm(VERTEX,MODEL_MATRIX,frond_crown,frond_reach,"
	if not _text("res://game/shaders/scenery_frond.gdshader").contains(call + "true,wm_tree_near("): return "the fronds do not call wm_palm"
	if not _text("res://game/shaders/scenery_palette.gdshader").contains(call + "COLOR.a<.9,wm_tree_near("): return "the midribs and trunk do not call wm_palm"
	return true

func test_opt_in_and_the_off_switch():
	var was := WorldMotion.off
	var shader: Shader = load("res://game/shaders/world_motion_cloth.gdshader")
	WorldMotion.off = true
	var still := ShaderMaterial.new(); still.shader = shader
	WorldMotion.opt_in(still, true)
	var held = still.get_shader_parameter("world_motion")
	var count := WorldMotion.slip_materials().size()
	var parent := Node.new()
	var attached = WorldMotion.attach(parent)
	parent.free()
	WorldMotion.off = false
	var moving := ShaderMaterial.new(); moving.shader = shader
	WorldMotion.opt_in(moving, true); WorldMotion.opt_in(moving, true)
	var grown := WorldMotion.slip_materials().size() - count
	var on = moving.get_shader_parameter("world_motion")
	WorldMotion.slip_forget(moving)
	# A material that is freed (a journey ends, its library goes) drops off the list by itself.
	var passing := ShaderMaterial.new(); passing.shader = shader
	WorldMotion.opt_in(passing, true)
	var with_passing := WorldMotion.slip_materials().size()
	passing = null
	var after_freed := WorldMotion.slip_materials().size()
	WorldMotion.off = was
	if held != null: return "off: opt_in still set world_motion to %s" % held
	if attached != null: return "off: a node was still attached"
	if on != 1.0: return "on: world_motion is %s" % on
	if grown != 1: return "a material opted in twice is listed %d times" % grown
	if with_passing - after_freed != 1: return "a freed material is still on the slipstream's list (%d, then %d)" % [with_passing, after_freed]
	return true

func test_cloth_materials():
	var was := WorldMotion.off
	WorldMotion.off = false
	var hung := WorldMotion.cloth(false, 1.2, Color(.5, .1, .1))
	var flown := WorldMotion.flag(.9, Vector3(-.45, 0, 0), Vector3(2, 0, 0))
	WorldMotion.off = was
	if not hung.shader.resource_path.ends_with("world_motion_cloth.gdshader"): return "cloth() uses %s" % hung.shader.resource_path
	if hung.get_shader_parameter("flag") != false or hung.get_shader_parameter("cloth_length") != 1.2: return "cloth() parameters wrong"
	if flown.get_shader_parameter("streams") != true or flown.get_shader_parameter("use_uv2") != false: return "flag() does not stream from a pin"
	if not (flown.get_shader_parameter("free_dir") as Vector3).is_equal_approx(Vector3(1, 0, 0)): return "flag() free_dir is not a unit vector"
	return true

func test_washing_lines_are_the_models_lines():
	var script := _text("res://tools/blender/scenery_village.py")
	for pair in [["village_yard_wash", "clothes_line(g,-2.7,2.75,2.04,.24,["], ["village_yard_line", "clothes_line(g,-3.27,3.3,2.15,.30,["]]:
		if not script.contains(pair[1]): return "%s's line changed in the Blender script: update WorldMotion.WASHING_LINES" % pair[0]
		var numbers: PackedStringArray = pair[1].trim_prefix("clothes_line(g,").trim_suffix(",[").split(",")
		var line: Vector4 = WorldMotion.WASHING_LINES[pair[0]]
		if absf(line.x - float(numbers[0])) > .001 or absf(line.y - float(numbers[1])) > .001 or absf(line.w - float(numbers[3])) > .001: return "%s: the line's ends or dip differ" % pair[0]
		# The clothes hang a centimetre under the wire.
		if absf(line.z - (float(numbers[2]) - .01)) > .011: return "%s: the line's height differs" % pair[0]
	return true

class FakeView:
	var cars: Array = []

func test_slipstream_follows_the_train_and_ignores_origin_jumps():
	var was := WorldMotion.off
	WorldMotion.off = false
	var tree := Engine.get_main_loop() as SceneTree
	var holder := Node3D.new(); tree.root.add_child(holder)
	var view := FakeView.new()
	for i in 9:
		var car := Node3D.new(); holder.add_child(car); car.position = Vector3(-22.0 * i, .5, 0); view.cars.append(car)
	var material := ShaderMaterial.new(); material.shader = load("res://game/shaders/scenery_foliage.gdshader")
	WorldMotion.opt_in(material, true)
	var node = WorldMotion.new()
	node._bind(view); node._looked = true
	var problem = true
	# 25 m/s along +x for a second (the train's place is sent every other frame: the 60th sends).
	for frame in 60:
		node._scan = 1000.0
		for car in view.cars: car.position.x += 25.0 / 60.0
		node._frame(1.0 / 60.0)
	var a: Vector4 = node.sent[0]; var b: Vector4 = node.sent[1]; var v: Vector4 = node.sent[2]
	var head: float = (view.cars[0] as Node3D).position.x
	if absf(v.z - 25.0) > .6 or v.x < .99: problem = "speed %.1f m/s, direction %.2f (25 along +x expected)" % [v.z, v.x]
	elif absf(a.x - (head + 11.0)) > .01: problem = "the nose is at %.1f, the head car at %.1f" % [a.x, head]
	elif not (a.x > a.z and a.z > b.x and b.x > b.z): problem = "the four points do not run from head to wake: %s %s" % [a, b]
	elif absf((head - 176.0 - 11.0 - v.z * WorldMotion.WAKE_SECONDS) - b.z) > .5: problem = "the wake ends at %.1f" % b.z
	elif material.get_shader_parameter("world_motion") != 1.0: problem = "the growth's material did not opt in"
	if problem is bool:
		# The floating origin jumps 1024 m: not movement (two frames: the second sends).
		for car in view.cars: car.position.x -= 1024.0
		node._scan = 1000.0; node._frame(1.0 / 60.0)
		for car in view.cars: car.position.x += 25.0 / 60.0
		node._scan = 1000.0; node._frame(1.0 / 60.0)
		if absf(float(node.sent[2].z) - 25.0) > .6: problem = "an origin jump changed the speed to %.1f" % node.sent[2].z
		elif absf(float(node.sent[0].x) - ((view.cars[0] as Node3D).position.x + 11.0)) > .01: problem = "after an origin jump the nose is sent at %.1f" % node.sent[0].x
	if problem is bool:
		# Standing: the slipstream goes out, and nothing more is sent.
		for frame in 90:
			node._scan = 1000.0; node._frame(1.0 / 60.0)
		if node.sent[2] != Vector4.ZERO or not node._sent_zero: problem = "a standing train still throws a slipstream: %s" % node.sent[2]
	WorldMotion.slip_forget(material)
	node.free(); holder.free()
	WorldMotion.off = was
	return problem

static func _houses(n: int, origin: Vector3) -> Array:
	var out := []
	for i in n:
		var centre := Vector2(13.0 + i * 31.0, 40.0 + (i % 7) * 23.0) - Vector2(origin.x, origin.z)
		var ring := PackedVector2Array([centre + Vector2(-5, -4), centre + Vector2(5, -4), centre + Vector2(5, 4), centre + Vector2(-5, 4)])
		out.append({centre = centre, floor_y = 2.0, ring = ring, detail = {kind = "house", angle = .3}})
	return out

func test_smoke_is_the_same_whenever_a_tile_is_built():
	var rail := func(x: float, _z: float) -> float: return absf(x) * .2
	var origin := Vector3(2048, 0, -1024)
	var plan := []
	for i in 40: plan.append({kind = "village_yard_fuel" if i % 2 == 0 else "village_dump", at = Vector3(5.0 + i * 17.0, 1.0, 9.0 + i * 3.0) - origin, angle = i * .4})
	plan.append({kind = "village_yard_wash", at = Vector3(1, 0, 1), angle = 0.0})
	for i in 20: plan.append({kind = "village_petty_shop", at = Vector3(900.0 + i * 13.0, 1.0, 400.0 + i * 7.0) - origin, angle = i * .3})
	var first := WorldMotion.smoke_sources(plan, _houses(200, origin), origin, rail)
	var again := WorldMotion.smoke_sources(plan, _houses(200, origin), origin, rail)
	if str(first) != str(again): return "two builds of one tile gave different smoke"
	# The same places seen from another floating origin: the same sources, absolutely.
	var moved := Vector3(1024, 0, 0)
	var plan2 := []
	for item in plan:
		var copy: Dictionary = item.duplicate(); copy.at = item.at + origin - moved; plan2.append(copy)
	var other := WorldMotion.smoke_sources(plan2, _houses(200, moved), moved, rail)
	if other.size() != first.size(): return "%d sources from one origin, %d from another" % [first.size(), other.size()]
	for i in first.size():
		if not (first[i].at + origin as Vector3).is_equal_approx(other[i].at + moved) or first[i].seed != other[i].seed: return "source %d moved with the origin" % i
	var kettles := first.filter(func(s): return s.kind == 1 and s.size < .35).size()
	var heaps := first.filter(func(s): return s.kind == 1).size() - kettles
	var kitchens := first.size() - heaps - kettles
	if kettles < 4 or kettles > 16: return "%d of 20 petty shops have tea on the boil" % kettles
	if heaps < 8 or heaps > 26: return "%d of 40 heaps smoulder" % heaps
	if first.size() > WorldMotion.SMOKE_MAX: return "%d sources in one tile" % first.size()
	if kitchens < 5: return "only %d kitchens smoke" % kitchens
	for s in first:
		if s.kind == 0 and absf(s.at.x + origin.x) * .2 > WorldMotion.SMOKE_REACH: return "a kitchen %.0f m from the line smokes" % (absf(s.at.x + origin.x) * .2)
		if s.kind == 0 and absf(s.at.y - 5.5) > .01: return "kitchen smoke starts at %.1f m, floor 2.0" % s.at.y
	return true

func test_smoke_keeps_the_kitchens_hours():
	if WorldMotion.smoke_hours(7.0, 0.0).x < .95 or WorldMotion.smoke_hours(18.5, 0.0).x < .95: return "no kitchen smoke at breakfast or supper"
	if WorldMotion.smoke_hours(2.0, 0.0) != Vector2.ZERO: return "smoke at two in the morning"
	if WorldMotion.smoke_hours(15.0, 0.0).x > .01: return "kitchen smoke in mid afternoon"
	if WorldMotion.smoke_hours(15.0, 0.0).y < .95: return "the heaps do not smoulder by day"
	if WorldMotion.smoke_hours(7.0, .8) != Vector2.ZERO: return "smoke in heavy rain"
	return true

func test_windows_at_full_night_are_as_before():
	# wm_window_on(night, pick) = smoothstep(pick * .72, pick * .72 + .10, night): 1 at full
	# night and 0 by day for every room, so only the dusk between differs.
	if not _text(INC).contains("float l_on = smoothstep(l_pick * .72, l_pick * .72 + .10, l_night);"): return "wm_window_on changed: update this test"
	var lit_at_half := 0
	for i in 101:
		var pick := i / 100.0
		if smoothstep(pick * .72, pick * .72 + .10, 1.0) != 1.0: return "room %.2f is not fully lit at night" % pick
		if smoothstep(pick * .72, pick * .72 + .10, 0.0) != 0.0: return "room %.2f is lit by day" % pick
		if smoothstep(pick * .72, pick * .72 + .10, .5) > .5: lit_at_half += 1
	return true if lit_at_half > 40 and lit_at_half < 80 else "%d of 101 rooms lit half way through dusk" % lit_at_half

func test_steam_rises_from_wet_roads_and_roofs_after_rain():
	if WorldMotion.steam_now(11.0, 0.0, .9, .2) < .95: return "no steam on a wet morning after the rain"
	if WorldMotion.steam_now(11.0, .5, .9, .2) != 0.0: return "steam while it rains"
	if WorldMotion.steam_now(11.0, 0.0, 0.0, .2) != 0.0: return "steam off dry ground"
	if WorldMotion.steam_now(22.0, 0.0, .9, .2) != 0.0: return "steam at night"
	if WorldMotion.steam_now(11.0, 0.0, .9, 1.0) > .3: return "as much steam under full cloud as in the sun"
	var rail := func(x: float, _z: float) -> float: return absf(x - 3000.0)
	var ground := func(_x: float, _z: float) -> float: return 4.0
	var origin := Vector3(2560, 0, 512)
	# A road running east across the tile at z = 100: the line is at absolute x = 3000.
	var road := PackedVector2Array([Vector2(-40, 100), Vector2(200, 100), Vector2(560, 100)])
	var a := WorldMotion.smoke_sources([], _houses(40, origin), origin, rail, [road], ground)
	if str(a) != str(WorldMotion.smoke_sources([], _houses(40, origin), origin, rail, [road], ground)): return "two builds gave different steam"
	var steam := a.filter(func(s): return s.kind == 2)
	if steam.size() < 6 or steam.size() > WorldMotion.STEAM_MAX: return "%d places steam" % steam.size()
	for s in steam:
		if s.at.x < 0.0 or s.at.x >= 512.0: return "steam off the tile at %s" % s.at
		if absf(s.at.x + origin.x - 3000.0) > WorldMotion.STEAM_REACH: return "steam %.0f m from the line" % absf(s.at.x + origin.x - 3000.0)
	# No roads given (the old call): no steam at all, the smoke as before.
	if WorldMotion.smoke_sources([], _houses(40, origin), origin, rail).any(func(s): return s.kind == 2): return "steam without roads"
	return true

func test_lamps_stand_on_their_models_and_keep_their_places():
	var origin := Vector3(1024, 0, 512)
	var plan := []
	for i in 30:
		plan.append({kind = ["village_shrine", "village_kurishupalli", "village_petty_shop"][i % 3], at = Vector3(20.0 + i * 15.0, 1.5, 30.0 + i * 4.0) - origin, angle = i * .7})
	var temple := {centre = Vector2(100, 100), floor_y = 3.0, ring = PackedVector2Array(), detail = {kind = "kerala_temple", position = Vector3(100, 0, 100), angle = .5, scale = Vector3(1.2, 1.0, 1.1), landmark = true}}
	var rail := func(_x: float, _z: float) -> float: return 80.0
	var first := WorldMotion.lamp_sources(plan, [temple], origin, rail)
	if str(first) != str(WorldMotion.lamp_sources(plan, [temple], origin, rail)): return "two builds of one tile gave different lamps"
	if first.size() > WorldMotion.LAMPS_MAX: return "%d lamps in a tile" % first.size()
	var flames := first.filter(func(s): return s.kind == 0)
	var candles := first.filter(func(s): return s.kind == 1)
	var bulbs := first.filter(func(s): return s.kind == 2)
	if flames.size() < 48 + 13 * 4 or (flames.size() - 48) % 13 != 0: return "%d oil flames: a temple's tower has 48 and each lit shrine 13" % flames.size()
	if candles.is_empty() or candles.size() > 50: return "%d candles before 10 chapels" % candles.size()
	if bulbs.is_empty() or bulbs.size() % 13 % 14 > 13: return "%d bulbs" % bulbs.size()
	# The tower's wicks ring its axis, a little out from the brass tiers, above the floor.
	var pose := Transform3D(Basis(Vector3.UP, .5).scaled_local(Vector3(1.2, 1.0, 1.1)), Vector3(100, 3.0, 100))
	var axis := pose * Vector3(3.4, 0, -4.3)
	var tower := 0
	for s in flames:
		var d := Vector2(s.at.x - axis.x, s.at.z - axis.z).length()
		if d < .9 and s.at.y > 3.9 and s.at.y < 6.7: tower += 1
	if tower != 48: return "%d of the tower's 48 wicks stand round its axis" % tower
	# A far temple's lamps are not drawn.
	var far := func(_x: float, _z: float) -> float: return 900.0
	if WorldMotion.lamp_sources([], [temple], origin, far).size() != 0: return "a temple 900 m from the line is lit"
	return true

func test_lamps_and_mist_keep_their_hours():
	if WorldMotion.lamp_hours(19.0, 0.0) != Vector2(1, 1): return "lamps and bulbs are not all lit at seven in the evening: %s" % WorldMotion.lamp_hours(19.0, 0.0)
	if WorldMotion.lamp_hours(13.0, 0.0) != Vector2.ZERO: return "lamps lit at midday"
	if WorldMotion.lamp_hours(5.5, 0.0).x < .95 or WorldMotion.lamp_hours(5.5, 0.0).y > 0.0: return "before dawn: the lamps lit, the bulbs off"
	if WorldMotion.mist_hour(6.0, 0.0) < .95: return "no mist at six"
	if WorldMotion.mist_hour(10.0, 0.0) != 0.0 or WorldMotion.mist_hour(22.0, 0.0) != 0.0: return "mist at ten in the morning or at night"
	if WorldMotion.mist_hour(6.0, .6) != 0.0: return "mist in the rain"
	return true

func test_mist_lies_on_paddy_and_water_only_on_one_lattice():
	if not WorldMotion.mist_lies(2, 0.0) or not WorldMotion.mist_lies(4, 0.0) or WorldMotion.mist_lies(1, 1.0) or WorldMotion.mist_lies(0, .3) or not WorldMotion.mist_lies(0, .9): return "mist lies on the wrong land"
	# Paddy west of local x = 256, gardens east of it.
	var land := func(x: float, _z: float) -> Array: return [2 if x < 256.0 else 1, 0.0]
	var ground := func(x: float, z: float) -> float: return 2.0 + fposmod(x + z, 3.0) * .01
	var rail := func(_x: float, _z: float) -> float: return 100.0
	var a := WorldMotion.mist_sources(Vector3(2048, 0, 1024), land, ground, rail)
	var b := WorldMotion.mist_sources(Vector3(2048, 0, 1024), land, ground, rail)
	if str(a) != str(b): return "two builds of one tile gave different mist"
	if a.size() < 40 or a.size() > 70: return "%d sheets over half a tile of paddy" % a.size()
	for s in a:
		if s.at.x >= 256.0 or s.at.x < 0.0 or s.at.z < 0.0 or s.at.z >= 512.0: return "a sheet lies off the paddy or off the tile at %s" % s.at
	# Neighbouring tiles share the lattice: no sheet is laid twice, none is left out.
	var all_land := func(_x: float, _z: float) -> Array: return [2, 0.0]
	var west := WorldMotion.mist_sources(Vector3(2048, 0, 1024), all_land, ground, rail)
	var east := WorldMotion.mist_sources(Vector3(2560, 0, 1024), all_land, ground, rail)
	var seen := {}
	for s in west: seen[Vector2i(roundi(s.at.x + 2048), roundi(s.at.z + 1024))] = true
	for s in east:
		if seen.has(Vector2i(roundi(s.at.x + 2560), roundi(s.at.z + 1024))): return "two tiles laid the same sheet"
	# Every lattice point in the two tiles' 1024 x 512 m is laid once (the ones on the outer
	# edge have too few neighbours inside the tile to count as a bank: the land callable is
	# asked only inside the tile).
	var cells := roundi(1024.0 / WorldMotion.MIST_CELL * 512.0 / WorldMotion.MIST_CELL)
	if absi(west.size() + east.size() - cells) > 12: return "%d sheets over two tiles, about %d expected" % [west.size() + east.size(), cells]
	return true

func test_patterns_belong_to_the_land_when_the_origin_moves():
	var inc := _text(INC)
	if not inc.contains("vec2 l_place = l_p.xz + world_motion_origin.xz;"): return "the wind's fronts are not placed on the map"
	if not inc.contains("(l_model[3].xz + world_motion_origin.xz)"): return "a tree's own pace is not tied to its place on the map"
	var was := WorldMotion.off
	WorldMotion.off = false
	var before := WorldMotion._origin
	var material := ShaderMaterial.new(); material.shader = load("res://game/shaders/world_motion_cloth.gdshader")
	WorldMotion.rebase(Vector3(2048, 0, -1024))
	WorldMotion.opt_in(material)
	var at_start = material.get_shader_parameter("world_motion_origin")
	WorldMotion.rebase(Vector3(3072, 0, -1024))
	var moved = material.get_shader_parameter("world_motion_origin")
	var listed := WorldMotion._all.size()
	WorldMotion.opt_in(material)
	var twice := WorldMotion._all.size() - listed
	material = null
	WorldMotion.rebase(before)
	var dropped := listed - WorldMotion._all.size()
	WorldMotion.off = was
	if at_start != Vector3(2048, 0, -1024): return "a material opted in after a rebase starts at origin %s" % at_start
	if moved != Vector3(3072, 0, -1024): return "a rebase left the material at %s" % moved
	if twice != 0: return "a material is listed twice for the origin"
	if dropped < 1: return "a freed material is still listed"
	return true

class FakeBatch:
	var triangles := []
	func triangle(kind: String, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color = Color.WHITE, uv: Array = [], uv2: Array = []) -> void:
		triangles.append({kind = kind, points = [a, b, c], normal = normal, uv2 = uv2})

func test_a_tarpaulin_is_held_at_the_slab_and_free_at_its_edge():
	var was := WorldMotion.off
	WorldMotion.off = false
	var materials := {}
	WorldMotion.add_materials(materials)
	var batch := FakeBatch.new()
	var a0 := Vector3(0, 2.7, 0); var a1 := Vector3(3, 2.7, 0); var b0 := Vector3(0, 2.3, -.75); var b1 := Vector3(3, 2.3, -.75)
	var drawn := WorldMotion.tarp(batch, materials, a0, a1, b1, b0, Vector3.UP, Color(.1, .3, .6, 0), .4)
	var tin := WorldMotion.tarp(FakeBatch.new(), materials, a0, a1, b1, b0, Vector3.UP, Color(.6, .6, .6, 3.0 / 15.0), .4)
	WorldMotion.off = true
	var off_drawn := WorldMotion.tarp(FakeBatch.new(), materials, a0, a1, b1, b0, Vector3.UP, Color(.1, .3, .6, 0), .4)
	var off_materials := {}
	WorldMotion.add_materials(off_materials)
	WorldMotion.off = was
	if not drawn or tin or off_drawn: return "tarp(): cloth %s, tin %s, off %s" % [drawn, tin, off_drawn]
	if not off_materials.is_empty(): return "off: add_materials still added %s" % [off_materials.keys()]
	if not materials.has(WorldMotion.TARP): return "no tarp material in the table"
	if batch.triangles.size() != 48: return "%d triangles for a tarp" % batch.triangles.size()
	for t in batch.triangles:
		if t.kind != WorldMotion.TARP: return "a tarp triangle on surface %s" % t.kind
		for i in 3:
			var p: Vector3 = t.points[i]
			var free: float = (2.7 - p.y) / .4
			if absf(float(t.uv2[i].x) - free) > .001: return "at %s the cloth is %.2f free, %.2f expected" % [p, t.uv2[i].x, free]
	return true

func test_washing_is_spread_on_some_walls_the_same_every_time():
	var spread := 0
	for i in 400:
		var a := Vector2(1000.0 + i * 37.0, 5000.0 + (i % 13) * 11.0)
		var b := a + Vector2(6.0 + (i % 5), 1.5)
		var plan := WorldMotion.drape_on(a, b)
		if str(plan) != str(WorldMotion.drape_on(a, b)): return "the same wall gave two answers"
		if plan.is_empty(): continue
		spread += 1
		if plan.from < 0.0 or plan.to > 1.0 or plan.to <= plan.from: return "a cloth runs from %.2f to %.2f of its wall" % [plan.from, plan.to]
		var width: float = (plan.to - plan.from) * a.distance_to(b)
		if width < 1.2 or width > 2.7: return "a cloth %.1f m wide" % width
	if spread < 50 or spread > 130: return "%d of 400 walls have washing on them" % spread
	if not WorldMotion.drape_on(Vector2(0, 0), Vector2(2.5, 0)).is_empty(): return "washing on a wall 2.5 m long"
	# Drawn on the tarp's cloth surface: over the top held, the hems free, and marked to lift off only.
	var batch := FakeBatch.new()
	WorldMotion.batch_quad(batch, Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, .5, 0), Vector3(0, .5, 0), Vector3(0, 0, 1), Color.RED, [Vector2(0, .3), Vector2(0, .3), Vector2(1, .3), Vector2(1, .3)])
	if batch.triangles.size() != 4: return "%d triangles for a quad of cloth (both windings)" % batch.triangles.size()
	for t in batch.triangles:
		if t.kind != WorldMotion.TARP or t.normal != Vector3(0, 0, 1): return "a drape triangle on %s facing %s" % [t.kind, t.normal]
		for i in 3:
			if absf(float(t.uv2[i].x) - (1.0 - (t.points[i].y - .5) * 2.0)) > .001: return "free %.2f at height %.2f" % [t.uv2[i].x, t.points[i].y]
	return true

func test_no_local_in_the_include_can_be_taken_for_a_uniform():
	# A shader's uniform declared after the include took the place of a local of the same
	# name inside the include's functions (the cloth's `flutter` uniform became a 1 m push):
	# every parameter and local there is named l_..., which no uniform is.
	var inc := _text(INC)
	var declared := RegEx.create_from_string("\\b(?:float|vec2|vec3|vec4|bool|int|mat3|mat4)\\s+(\\w+)\\s*(?:=|;|,|\\))")
	var seen := 0
	for m in declared.search_all(inc):
		var name := m.get_string(1)
		if name.begins_with("world_motion") or name.begins_with("WM_") or name == "weather_wind" or name == "detail_hand_over": continue
		seen += 1
		if not name.begins_with("l_"): return "the include declares `%s`: name it l_%s" % [name, name]
	if seen < 100: return "only %d locals and parameters found in the include" % seen
	var uniform := RegEx.create_from_string("uniform\\s+\\w+\\s+(l_\\w+)")
	for path: String in USERS:
		var found := uniform.search(_text(path))
		if found != null: return "%s has a uniform named %s" % [path, found.get_string(1)]
	return true

func test_the_evening_haze_lies_over_houses_close_together():
	var origin := Vector3(1024, 0, 2048)
	var homes := []
	# A hamlet of nine houses round local (100, 100), and one house alone at (400, 400).
	for i in 9: homes.append(Vector3(80.0 + (i % 3) * 22.0, 3.0, 80.0 + (i / 3) * 22.0))
	homes.append(Vector3(400, 3.0, 400))
	var rail := func(_x: float, _z: float) -> float: return 120.0
	var haze := WorldMotion.haze_sources(origin, homes, rail)
	if str(haze) != str(WorldMotion.haze_sources(origin, homes, rail)): return "two builds gave different haze"
	if haze.is_empty(): return "no haze over a hamlet"
	for sheet in haze:
		if Vector2(sheet.at.x - 100.0, sheet.at.z - 100.0).length() > 110.0: return "haze %.0f m from the hamlet" % Vector2(sheet.at.x - 100.0, sheet.at.z - 100.0).length()
		if sheet.at.y < 8.0 or sheet.at.y > 11.0: return "haze at %.1f m over a floor at 3.0" % sheet.at.y
	var far := func(_x: float, _z: float) -> float: return 900.0
	if not WorldMotion.haze_sources(origin, homes, far).is_empty(): return "haze 900 m from the line"
	if WorldMotion.haze_hour(18.3, 0.0) < .95 or WorldMotion.haze_hour(13.0, 0.0) != 0.0 or WorldMotion.haze_hour(18.3, .6) != 0.0: return "the haze keeps the wrong hours"
	return true

func test_a_palms_shadow_caster_moves_about_the_palms_own_crown():
	# The library's own crowns, read from its text (loading the library loads half the game).
	var crowns := RegEx.create_from_string("\"(Coconut_\\w+)\":Vector3\\(([0-9.]+),([0-9.]+),([0-9.]+)\\)")
	var library_crowns := {}
	for m in crowns.search_all(_text("res://game/scenery_library.gd").get_slice("const PALM_CROWNS", 1).get_slice("\n", 0)):
		library_crowns[m.get_string(1)] = Vector3(float(m.get_string(2)), float(m.get_string(3)), float(m.get_string(4)))
	if library_crowns.size() != 3 or str(WorldMotion.PALM_CROWNS) != str(library_crowns): return "WorldMotion.PALM_CROWNS %s differs from the library's %s" % [WorldMotion.PALM_CROWNS, library_crowns]
	var was := WorldMotion.off
	WorldMotion.off = false
	var bare := ArrayMesh.new()
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)])
	bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var kept := bare.duplicate() as ArrayMesh
	var marker := StandardMaterial3D.new()
	kept.surface_set_material(0, marker)
	WorldMotion.dress_shadow("tf3_KL_LS_Coconut_Leaning_B", [{mesh = bare}, {mesh = kept}])
	var other := bare.duplicate() as ArrayMesh
	other.surface_set_material(0, null)
	WorldMotion.dress_shadow("tf3_KL_LS_Jackfruit_Tree", [{mesh = other}])
	WorldMotion.off = was
	var dressed := bare.surface_get_material(0) as ShaderMaterial
	if dressed == null or not dressed.shader.resource_path.ends_with("world_motion_shadow.gdshader"): return "a palm's bare shadow mesh got no moving material"
	if dressed.get_shader_parameter("frond_crown") != library_crowns.Coconut_Leaning_B: return "the shadow bends about %s" % dressed.get_shader_parameter("frond_crown")
	if kept.surface_get_material(0) != marker: return "a mesh with its own material was changed"
	if other.surface_get_material(0) != null: return "a jackfruit's shadow was dressed as a palm's"
	return true

func test_tile_lamps_smoke_and_mist_are_drawn_only_in_their_hours():
	var was := WorldMotion.off
	WorldMotion.off = false
	var want_before: Array[bool] = WorldMotion._want.duplicate()
	var tree := Engine.get_main_loop() as SceneTree
	var holder := Node3D.new(); tree.root.add_child(holder)
	var manager = WorldMotion.new()
	WorldMotion._want = [true, true, true]
	var nodes := []
	for kind in 3:
		var node := Node3D.new()
		WorldMotion._timed(node, kind)
		holder.add_child(node)
		nodes.append(node)
	var gone := Node3D.new()
	WorldMotion._timed(gone, 2)
	gone.free()
	# Midday, dry: smoke only (the heaps); no lamp, no mist.
	WorldMotion._want = [false, true, false]
	manager._show_timed()
	var midday := [nodes[0].visible, nodes[1].visible, nodes[2].visible]
	# A tile built now starts as the hour has it.
	var late := Node3D.new()
	WorldMotion._timed(late, 0)
	var late_shown := late.visible
	WorldMotion._want = [true, true, true]
	manager._show_timed()
	var evening := [nodes[0].visible, nodes[1].visible, nodes[2].visible]
	var listed := WorldMotion._timed_ids.has(gone.get_instance_id()) if is_instance_valid(gone) else false
	late.free(); manager.free(); holder.free()
	WorldMotion._lock.lock(); WorldMotion._timed_ids = PackedInt64Array(); WorldMotion._timed_kinds = PackedByteArray(); WorldMotion._timed_count = 0; WorldMotion._lock.unlock()
	WorldMotion._want = want_before
	WorldMotion.off = was
	if midday != [false, true, false]: return "at midday the tile's lamps, smoke, mist are shown %s" % [midday]
	if late_shown: return "a tile built at midday shows its lamps"
	if evening != [true, true, true]: return "in the evening they are shown %s" % [evening]
	if listed: return "a freed tile's node is still listed"
	return true
