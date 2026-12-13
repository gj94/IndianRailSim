extends RefCounted
## Rules of game/sky_water_life.gd (agent skywater, docs/sky-water-life.md) on synthetic
## tiles: a straight railway along z = 60, wet fields, a lake and a station.
const Life := preload("res://game/sky_water_life.gd")
const Chunk := preload("res://game/geographic_scenery_chunk.gd")
const Library := preload("res://game/scenery_library.gd")
const RAIL_Z := 60.0

class Geo:
	var station_sites := {}
	var vegetation_clearance = null
	func height_at(_x: float, _z: float) -> float: return 2.0
	func ground_at(x: float, z: float) -> float: return height_at(x, z)
	func nearest_rail(x: float, z: float) -> Dictionary: return {distance = absf(z - 60.0), s = 60000.0 + x, height = 2.5, bridge = false}

class Assets:
	var catalog := {}

func _chunk(tile_x: int, land: int = 2) -> Chunk:
	Life.OFF = false
	Life.prepare()
	Life.KEEP = true
	var c := Chunk.new(Geo.new(), {}, Assets.new())
	c.origin = Vector3(tile_x * 512, 0, 0)
	c.mask.resize(4096); c.mask.fill(land)
	c.library = Library.new(null)
	c.root = Node3D.new()
	return c

func _lake(c, centre: Vector2, size: Vector2) -> void:
	var ring := []
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		ring.append([centre.x + corner.x * size.x * .5, centre.y + corner.y * size.y * .5])
	var feature := {kind = "water", id = "lake", tags = {"natural": "water", "water": "lake"}, water_height = .5, geometry = {type = "Polygon", coordinates = [ring]},
		triangles = [[ring[0], ring[1], ring[2]], [ring[0], ring[2], ring[3]]]}
	c.tile_features.append(feature)
	c.water_levels.append({geometry = feature.geometry, height = .5})

func _node(c, kind: String) -> Node:
	for node in c.root.get_children():
		if node.get_meta("sky_water_kind", "") == kind: return node
	return null

func _done(c) -> void:
	c.root.free()

func test_each_kind_keeps_its_hours_and_weather():
	var night: Dictionary = Life.shares(0.5, 0.0, 0.0)
	for kind: String in night:
		if kind not in ["firefly", "aircraft", "rise"] and not Life.Meshes.BOATS.has(kind.trim_suffix("_wake")) and float(night[kind]) > 0.001: return "%s out at half past midnight" % kind
	if night.firefly < .3 or Life.shares(0.5, 0.0, 0.0, 1.0).firefly < .99: return "No fireflies on a damp night"
	if Life.shares(12.0, 0.0, 0.0, 1.0).firefly > 0.0 or Life.shares(0.5, 1.0, 0.0, 1.0).firefly > 0.0: return "Fireflies by day or in a downpour"
	var noon: Dictionary = Life.shares(12.0, 0.0, 0.0)
	if noon.egret_field < .99 or noon.kite < .99 or noon.pigeon < .99 or noon.cormorant < .99: return "Birds missing at a clear noon: %s" % noon
	if noon.egret_line > .2 or noon.crow_line > .1: return "Roosting flights at noon: %s" % noon
	var dusk: Dictionary = Life.shares(18.0, 0.0, 0.0)
	if Life.shares(18.9, 0.0, 0.0).bat_line < .95 or noon.bat_line > 0.0: return "Flying foxes at the wrong hour"
	if dusk.egret_line < .95 or dusk.crow_line < .95: return "No flights to roost at dusk: %s" % dusk
	if Life.shares(6.6, 0.0, 0.0).kite > 0.0: return "Kites up before the day has warmed"
	if night.canoe < 1.0 or night.houseboat_wake < 1.0: return "Boats off the water on a dry night"
	if Life.shares(12.0, .8, .5, 1.0, .9).canoe > 0.0 or Life.shares(12.0, .8, .5, 1.0, .9).ducks > 0.0: return "Boats out on water that has risen"
	var storm: Dictionary = Life.shares(12.0, 1.0, .9)
	if storm.kite > 0.0 or storm.pigeon > 0.0: return "Kites or pigeons wheeling in a downpour"
	if storm.egret_field > .5 or storm.egret_field < .2: return "Egrets in a downpour should be few, not none: %s" % storm.egret_field
	return true

func test_egrets_stand_in_wet_fields_clear_of_the_line_and_are_listed_for_the_keeper():
	var c := _chunk(0)
	var counts := Life.add(c)
	var node := _node(c, "egret_field")
	if node == null or counts.egrets < 6: return "Too few egrets on a tile of paddy: %s" % counts
	var transforms: Array = node.get_meta("transforms"); var customs: Array = node.get_meta("customs")
	for i in transforms.size():
		var p: Vector3 = transforms[i].origin
		if p.x < 1 or p.z < 1 or p.x > 511 or p.z > 511: return "Egret outside its tile at %s" % p
		if absf(p.z - RAIL_Z) < 22.0: return "Egret %.1f m from the line" % absf(p.z - RAIL_Z)
		if customs[i].g >= 0.0: return "An egret in the air before any train"
		# Its flight leads away from the line.
		var away := Vector2.from_angle(customs[i].b * TAU)
		if away.y * signf(p.z - RAIL_Z) < .5: return "Egret at %s would fly %s, towards the line" % [p, away]
	var groups: Array = node.get_meta("flush_groups")
	var listed := 0
	for group: Dictionary in groups:
		listed += int(group.count)
		if absf(group.at.z - RAIL_Z) < 24.0: return "Group centre inside 24 m"
	if listed != transforms.size(): return "Groups list %d of %d birds" % [listed, transforms.size()]
	if not node.is_in_group(&"sky_water_flush"): return "Egrets not in the keeper's group"
	var crows := _node(c, "crow_ground")
	if crows == null: return "No crows on the ground beside the line"
	for t: Transform3D in crows.get_meta("transforms"):
		if absf(t.origin.z - RAIL_Z) < 22.0 or absf(t.origin.z - RAIL_Z) > 75.0: return "Ground crow %.0f m from the line" % absf(t.origin.z - RAIL_Z)
	if not crows.is_in_group(&"sky_water_flush"): return "Ground crows not listed for the keeper"
	if (node as MultiMeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: return "Birds cast shadows"
	_done(c)
	return true

func test_a_bird_put_up_never_comes_near_the_track():
	# The nearest an egret stands is 22 m; through its whole flight it must stay outside the
	# structure gauge with room to spare, whichever way it turns and wherever it is in the group.
	for kind in ["egret_field", "egret_wade", "crow_ground"]:
		var stood: float = Life.GAUGE if kind == "egret_wade" else 22.0
		for turn in [-1.0, 1.0]:
			for lateral in [Vector2(-.5, -.5), Vector2(.5, -.5), Vector2(0, 0), Vector2(.5, .5)]:
				for i in 201:
					var u := i / 200.0
					# The line runs along x; the bird stood at +z and flies off towards +z (within .06 turns).
					for swing in [-.06, 0.0, .06]:
						var p := Life.loop_at(kind, u, Vector2.from_angle((.25 + swing) * TAU), turn, lateral)
						var from_track := stood + p.z
						if from_track < 8.0 and p.y < 7.0: return "%s %.1f m from the track centre, %.1f m up, at u %.2f" % [kind, from_track, p.y, u]
						if p.y < -.01: return "%s under the ground at u %.2f" % [kind, u]
		var back := Life.loop_at(kind, 1.0, Vector2(0, 1), 1.0, Vector2(.5, .5))
		if back.length() > .01: return "%s does not come back to where it stood" % kind
	return true

func test_waders_and_stakes_are_in_the_water_and_clear_of_the_line():
	var c := _chunk(0, 0)
	_lake(c, Vector2(256, 300), Vector2(420, 380))
	var counts := Life.add(c)
	var waders := _node(c, "egret_wade")
	if waders == null or counts.waders < 3: return "No egrets wading at a lake's edge: %s" % counts
	for t: Transform3D in waders.get_meta("transforms"):
		var p := Vector2(t.origin.x, t.origin.z)
		if not c._inside(p, c.water_levels[0].geometry): return "Wader on dry land at %s" % p
		if absf(p.y - RAIL_Z) < Life.GAUGE: return "Wader %.1f m from the line" % absf(p.y - RAIL_Z)
		if absf(t.origin.y - .5) > .2: return "Wader not at the water's level"
	var stakes := _node(c, "stakes")
	if stakes == null or counts.stakes < 2: return "No fishing stakes in a lake: %s" % counts
	for t: Transform3D in stakes.get_meta("transforms"):
		var p := Vector2(t.origin.x, t.origin.z)
		if not c._inside(p, c.water_levels[0].geometry): return "Stake on dry land at %s" % p
		if absf(p.y - RAIL_Z) < 22.0: return "Stake %.1f m from the line" % absf(p.y - RAIL_Z)
	if counts.cormorants > counts.stakes: return "More cormorants than stakes"
	_done(c)
	return true

func test_a_rebuilt_tile_is_identical_and_tiles_differ():
	var a := _chunk(3); _lake(a, Vector2(256, 300), Vector2(420, 380)); Life.add(a)
	var b := _chunk(3); _lake(b, Vector2(256, 300), Vector2(420, 380)); Life.add(b)
	if a.root.get_child_count() == 0: return "Nothing placed"
	if a.root.get_child_count() != b.root.get_child_count(): return "A rebuilt tile has a different number of batches"
	for i in a.root.get_child_count():
		var x: Node = a.root.get_child(i); var y: Node = b.root.get_child(i)
		if x.get_meta("sky_water_kind") != y.get_meta("sky_water_kind"): return "Batches in a different order"
		if str(x.get_meta("transforms")) != str(y.get_meta("transforms")): return "%s moved on a rebuild" % x.get_meta("sky_water_kind")
		if x.has_meta("customs") and str(x.get_meta("customs")) != str(y.get_meta("customs")): return "%s changed its data on a rebuild" % x.get_meta("sky_water_kind")
	var other := _chunk(4); _lake(other, Vector2(256, 300), Vector2(420, 380)); Life.add(other)
	var wa := _node(a, "egret_wade"); var wo := _node(other, "egret_wade")
	if wa != null and wo != null and str(wa.get_meta("transforms")) == str(wo.get_meta("transforms")): return "Two tiles carry the same birds"
	_done(a); _done(b); _done(other)
	return true

func test_wheeling_and_crossing_birds_fly_over_the_wires():
	var found := {kite = 0, crow_wander = 0, egret_wander = 0, pigeon = 0, egret_line = 0, crow_line = 0, bat_line = 0}
	for tile in 40:
		var c := _chunk(tile, 0 if tile % 2 == 0 else 2)
		c.geo.station_sites = {Vector2i(tile, 0): [{code = "T%d" % tile, centre = Vector3(tile * 512 + 250.0, 2.0, 70.0), basis = Basis(), extent = Vector2(300, 30)}]}
		Life.add(c)
		for node in c.root.get_children():
			var kind: String = node.get_meta("sky_water_kind", "")
			if not found.has(kind): continue
			found[kind] += 1
			for data: Color in node.get_meta("customs"):
				var height := data.b * 100.0
				var least: float = {kite = 35.0, crow_wander = 18.0, egret_wander = 18.0, pigeon = 17.0, egret_line = 25.0, crow_line = 25.0, bat_line = 25.0}[kind]
				if height < least: return "%s only %.1f m up" % [kind, height]
				if kind in ["kite", "pigeon", "crow_wander", "egret_wander"] and data.g * 100.0 < 20.0: return "%s wheels too tightly" % kind
		_done(c)
	for kind: String in found:
		if found[kind] == 0: return "No %s on forty tiles" % kind
	if found.pigeon != 40: return "Pigeons over %d of 40 stations" % found.pigeon
	return true

func test_the_off_switch_leaves_everything_out():
	var c := _chunk(0)
	Life.OFF = true
	var counts := Life.add(c)
	Life.OFF = false
	if c.root.get_child_count() != 0: return "Birds placed with the switch off"
	for key: String in counts:
		if int(counts[key]) != 0: return "Counted %s with the switch off" % key
	_done(c)
	return true

func test_the_keeper_writes_a_flight_and_takes_it_back():
	var c := _chunk(0)
	Life.add(c)
	var node := _node(c, "egret_field") as MultiMeshInstance3D
	if node == null: return "No egrets"
	var keeper = load("res://game/sky_water_keeper.gd").new()
	var groups: Array = node.get_meta("flush_groups")
	var customs: PackedColorArray = node.get_meta("flush_customs")
	var before := customs.duplicate()
	keeper._write(node.multimesh, customs, groups[0], 12.5)
	# The keeper's own copy stays as built: each write starts from it.
	if customs != before: return "The keeper changed its record of the birds"
	keeper._write(node.multimesh, customs, groups[0], -1.0)
	keeper.free()
	_done(c)
	return true

func test_bird_meshes_carry_both_poses():
	Life.OFF = false
	Life.prepare()
	for kind: String in Life.Meshes.BIRDS:
		var mesh: ArrayMesh = Life.meshes[kind]
		var arrays := mesh.surface_get_arrays(0)
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		if count < 60 or count > 400: return "%s has %d vertices" % [kind, count]
		if arrays[Mesh.ARRAY_CUSTOM0] == null or arrays[Mesh.ARRAY_CUSTOM0].size() != count * 4: return "%s has no standing pose" % kind
		var wing := 0
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			if uv.x > 0.0: wing += 1
		if wing != 16: return "%s has %d wing vertices" % [kind, wing]
		# Standing (the kinds that do), the feet are on the ground and nothing is under it.
		if kind not in ["egret", "crow"]: continue # (a cormorant stands on a stake, wings drooping below its feet)
		var low := INF
		var pose: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		for i in count: low = minf(low, pose[i * 4 + 1])
		if low < -.02 or low > .02: return "%s stands %.3f m off the ground" % [kind, low]
	return true

func test_a_boats_whole_beat_is_on_its_water_and_clear_of_the_railway():
	var boats := 0
	for tile in 6:
		var c := _chunk(tile, 0)
		_lake(c, Vector2(256, 300), Vector2(440, 380))
		Life.add(c)
		for node in c.root.get_children():
			var kind: String = node.get_meta("sky_water_kind", "")
			if not Life.Meshes.BOATS.has(kind): continue
			var spec: Dictionary = Life.Meshes.BOATS[kind]
			var transforms: Array = node.get_meta("transforms"); var customs: Array = node.get_meta("customs")
			for i in transforms.size():
				boats += 1
				var data: Color = customs[i]
				var around := 2.0 * data.g * 1000.0 + TAU * float(spec.turn)
				for k in 240:
					var place := Life.boat_place(kind, data, around / maxf(data.b * 10.0, .01) * k / 240.0)
					var hull: Vector3 = transforms[i] * Vector3(place.x, 0, place.z)
					# Bow and stern too.
					var ahead: Vector3 = (transforms[i].basis * Basis(Vector3.UP, place.w)) * Vector3(0, 0, -float(spec.length) * .5)
					for p: Vector3 in [hull, hull + ahead, hull - ahead]:
						if not c._inside(Vector2(p.x, p.z), c.water_levels[0].geometry): return "%s leaves its water at %s" % [kind, p]
						if absf(p.z - RAIL_Z) < 30.0: return "%s %.1f m from the line" % [kind, absf(p.z - RAIL_Z)]
				if absf(transforms[i].origin.y - .5) > .2: return "%s not at the water's level" % kind
		_done(c)
	if boats < 3: return "Too few boats on six lakes: %d" % boats
	return true

class RailChunk:
	var geo = null
	var origin := Vector3(2048, 0, 4096)
	var root := Node3D.new()

func test_crows_take_ordinary_mast_tops_and_leave_away_from_the_track():
	Life.OFF = false; Life.prepare(); Life.KEEP = true
	var chunk := RailChunk.new()
	var placed := 0
	for i in 400:
		# A mast 3.2 m left of a track along x, every 55 m; every tenth a portal, every seventh an anchor mast.
		var post := Vector3(i * 55.0, 2.0, -3.2)
		var anchor := {contact = Vector3(i * 55.0, 8.1, 0.0)}
		if i % 7 == 0: anchor["terminate"] = {post = 0}
		Life.mast(chunk, {posts = [post], anchors = [anchor], portal = i % 10 == 0})
	var node := chunk.root.get_node_or_null("SkyWater_crow_mast")
	if node == null: return "No crows on four hundred masts"
	var transforms: Array = node.get_meta("transforms"); var customs: Array = node.get_meta("customs")
	placed = transforms.size()
	if placed < 8 or placed > Life.MAST_BIRDS: return "%d crows on four hundred masts" % placed
	if (node as MultiMeshInstance3D).multimesh.visible_instance_count != placed: return "Shown birds and placed birds differ"
	for i in placed:
		var p: Vector3 = transforms[i].origin
		var index := roundi(p.x / 55.0)
		if index % 10 == 0 or index % 7 == 0: return "Crow on a portal or an anchor mast"
		if absf(p.y - (2.0 + Life.MAST_TOP)) > .01: return "Crow not on the mast's top"
		if absf(p.z) < 3.1: return "Crow inside the mast, towards the track"
		var away := Vector2.from_angle(customs[i].b * TAU)
		if away.y > -.99: return "Crow would not leave straight away from the track: %s" % away
		for turn in [-1.0, 1.0]:
			for k in 101:
				var q := Life.loop_at("crow_mast", k / 100.0, away, turn, Vector2(.5, .5))
				if p.z + q.z > p.z + .001: return "Crow flies %.2f m towards the track" % q.z
				if q.y < -.001: return "Crow dips under the mast top"
	chunk.root.free()
	return true

func test_the_renderers_time_is_read_back_from_four_coarse_readings():
	for time in [0.0, .4, 7.93, 15.99, 16.02, 255.5, 256.01, 1000.25, 3599.9]:
		# What an 8-bit pixel keeps of each reading.
		var q := func(v: float) -> float: return roundf(v * 255.0) / 255.0
		var read := Life.decode_time(q.call(fposmod(time, 1.0)), q.call(fposmod(time / 16.0, 1.0)), q.call(fposmod(time / 256.0, 1.0)), q.call(time / 4096.0))
		if absf(read - time) > .01: return "TIME %.2f read back as %.2f" % [time, read]
	return true

func _pond(c, centre: Vector2, size: Vector2) -> void:
	var ring := []
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		ring.append([centre.x + corner.x * size.x * .5, centre.y + corner.y * size.y * .5])
	var feature := {kind = "water", id = "pond", tags = {"natural": "water", "water": "pond"}, water_height = .5, geometry = {type = "Polygon", coordinates = [ring]},
		triangles = [[ring[0], ring[1], ring[2]], [ring[0], ring[2], ring[3]]]}
	c.tile_features.append(feature)
	c.water_levels.append({geometry = feature.geometry, height = .5})

func test_terns_wheel_over_open_water_clear_of_the_bridge():
	var flocks := 0
	for tile in 12:
		var c := _chunk(tile, 0)
		_lake(c, Vector2(256, 290), Vector2(480, 420))
		Life.add(c)
		var node := _node(c, "tern")
		if node != null:
			flocks += 1
			var customs: Array = node.get_meta("customs")
			var at: Vector3 = node.get_meta("transforms")[0].origin
			var radius: float = customs[0].g * 100.0
			# The wheel's widest: its radius swollen by a fifth, its middle wandering half a radius, the flock's spread.
			var reach := radius * 1.22 + radius * .5 + float(Life.KINDS.tern.spread) * .5
			if absf(at.z - RAIL_Z) - reach < 30.0: return "Terns come within %.0f m of the line" % (absf(at.z - RAIL_Z) - reach)
			if customs[0].b * 100.0 * .9 < 5.0: return "Terns skim under 5 m"
			if not c._inside(Vector2(at.x, at.z), c.water_levels[0].geometry): return "Terns' wheel centred on land"
		_done(c)
	if flocks < 6: return "Terns over %d of 12 lakes" % flocks
	return true

func test_lilies_and_fireflies_keep_their_places():
	var lilies := 0; var flies := 0
	for tile in 10:
		var c := _chunk(tile, 0)
		_pond(c, Vector2(256, 300), Vector2(120, 90))
		var counts := Life.add(c)
		var pads := _node(c, "lily")
		if pads != null:
			lilies += 1
			for t: Transform3D in pads.get_meta("transforms"):
				if not c._inside(Vector2(t.origin.x, t.origin.z), c.water_levels[0].geometry): return "Lilies on land"
				if absf(t.origin.y - .5) > .1: return "Lilies not on the water"
		var rings := _node(c, "rise")
		if rings != null:
			for t: Transform3D in rings.get_meta("transforms"):
				# (A rise wanders 3.5 m from its place and spreads 2.4 m.)
				for d in [Vector2(5.9, 0), Vector2(-5.9, 0), Vector2(0, 5.9), Vector2(0, -5.9)]:
					if not c._inside(Vector2(t.origin.x, t.origin.z) + d, c.water_levels[0].geometry): return "A fish rises on the bank"
		var wings := _node(c, "flutter")
		if wings != null:
			for t: Transform3D in wings.get_meta("transforms"):
				# (They wander up to 3 m, a dragonfly's dart 2.5 m.)
				if absf(t.origin.z - RAIL_Z) < 10.0: return "A butterfly's place %.0f m from the line" % absf(t.origin.z - RAIL_Z)
				if t.origin.y < 2.4: return "A butterfly in the ground"
		var sparks := _node(c, "firefly")
		if sparks != null:
			flies += 1
			if counts.fireflies > Life.FIREFLIES_A_TILE: return "Too many fireflies: %d" % counts.fireflies
			for t: Transform3D in sparks.get_meta("transforms"):
				var d := absf(t.origin.z - RAIL_Z)
				if d < 9.0 or d > 90.0: return "Firefly %.0f m from the line" % d
				if c._inside(Vector2(t.origin.x, t.origin.z), c.water_levels[0].geometry) and absf(t.origin.x - 256.0) < 50.0 and absf(t.origin.z - 300.0) < 35.0: return "Fireflies out over a pond"
				if t.origin.y < 2.4 or t.origin.y > 6.0: return "Firefly %.1f m over the ground" % (t.origin.y - 2.0)
		_done(c)
	if lilies < 3: return "Lilies on %d of 10 ponds" % lilies
	if flies < 8: return "Fireflies on %d of 10 tiles" % flies
	return true

func test_drongos_sit_on_the_catenary_only_where_it_is_well_over_the_contact_wire():
	Life.OFF = false; Life.prepare(); Life.KEEP = true
	var chunk := RailChunk.new()
	for i in 600:
		# A span of 54 m along x: contact wire 6.1 m up, the catenary a metre over it at the
		# support and sagging half a metre by mid-span (eight pieces, as the layout cuts them).
		var x0 := i * 54.0
		var contacts := []; var messengers := []
		for j in 7:
			var t := j / 6.0
			contacts.append(Vector3(x0 + t * 54.0, 6.6, 0))
			messengers.append(Vector3(x0 + t * 54.0, 7.6 - .5 * sin(PI * t), 0))
		Life.wire(chunk, {kind = "run" if i % 9 != 0 else "overlap", contacts = contacts, messengers = messengers})
	var node := chunk.root.get_node_or_null("SkyWater_wire_bird")
	if node == null: return "No drongos on six hundred spans"
	var kingfishers := chunk.root.get_node_or_null("SkyWater_wire_kingfisher")
	if kingfishers == null or kingfishers.get_meta("transforms").size() < 3: return "No kingfishers on six hundred spans"
	for t: Transform3D in kingfishers.get_meta("transforms"):
		if t.origin.y - 6.6 < Life.WIRE_CLEAR: return "Kingfisher too near the contact wire"
	var transforms: Array = node.get_meta("transforms"); var customs: Array = node.get_meta("customs")
	if transforms.size() < 10 or transforms.size() > Life.WIRE_BIRDS: return "%d drongos on six hundred spans" % transforms.size()
	for i in transforms.size():
		var p: Vector3 = transforms[i].origin
		var span := floori(p.x / 54.0)
		if span % 9 == 0: return "Drongo on an overlap span's wire"
		var along := p.x - span * 54.0
		if along > 9.1: return "Drongo %.1f m out along the span" % along
		if p.y - 6.6 < Life.WIRE_CLEAR: return "Drongo %.2f m over the contact wire" % (p.y - 6.6)
		if absf(p.y - (7.6 - .5 * sin(PI * along / 54.0))) > .05: return "Drongo not on the wire"
		# Its sally goes out to the side and never dips under the wire.
		var away := Vector2.from_angle(customs[i].b * TAU)
		if absf(away.x) > .01: return "Drongo's sally not square to the line"
		for turn in [-1.0, 1.0]:
			for k in 51:
				var q := Life.loop_at("wire_bird", k / 50.0, away, turn)
				if q.y < -.001: return "Drongo dips under its wire"
				if q.z * signf(away.y) < -.001: return "Drongo crosses to the other side"
	chunk.root.free()
	return true
