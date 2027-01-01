extends RefCounted
## What hangs, is painted and is pasted on the station building's wall to the platform (docs/station-life.md): the
## reservation charts, the board of trains, fares, circulars, warnings, plates over the doors and out from the wall,
## the switchboard with its pipes, a cooler and the stain below it, papers half torn off. A real wall is full of it
## by the booking hall and thins out along the wings.
## Placed between the doors and windows that kerala_station_building.gd draws; drawn joined with the platform's
## other things (station_life_kit.gd), so all of it together is no draw call more.
## TRAIN_GAME_NO_STATION_WALLS=1 leaves it out (for comparisons).
const Building := preload("res://game/kerala_station_building.gd")

static var off := OS.get_environment("TRAIN_GAME_NO_STATION_WALLS") == "1"

## Metres of wall each takes.
const WIDE := {"w_times": 1.62, "w_chart": 1.56, "w_fares": 1.18, "w_notice": 1.50, "w_map": 1.58, "w_counter": 1.30, "w_warn_a": 1.32, "w_warn_b": 1.32, "w_warn_c": .68, "w_warn_d": 1.32,
	"w_bills": 1.52, "w_help": 1.16, "w_fire": .36, "w_switch": .98, "w_aid": .60, "w_complain": .60, "w_cooler": 1.12, "w_spit": 1.64, "w_clean": 1.74, "w_ticket": 1.74, "w_foot": 1.74, "w_bridge": 1.74, "w_smoke": 1.08}
const SMALL := ["w_fire", "w_aid", "w_complain", "w_warn_c", "w_smoke"]
## Painted straight on the wall high up, so that something low may hang below it.
const PAINTED := ["w_clean", "w_ticket", "w_foot", "w_bridge"]

## The wall's openings to the platform, and what already hangs there: [[from, to]] along the building; and its doors
## [[x, top]] from the middle outwards. `kind` as Building.style().
static func openings(kind: String, length: float) -> Dictionary:
	var shut := []; var doors := []; var middles := []
	match kind:
		"large":
			var centre: float = minf(26.0, length * .36)
			for side in [-1.0, 1.0]:
				var a: float = side * centre * .5; var b: float = side * length * .5
				for x: float in Building._bays(absf(b - a) - 1.0, 3.4): shut.append([(a + b) * .5 + x - .80, (a + b) * .5 + x + .80])
				shut.append([a - .30, a + .30]); shut.append([b - .30, b + .30])
			for x: float in Building._bays(centre - 2.0, 3.4):
				if absf(x) > 2.0: shut.append([x - 1.0, x + 1.0]); doors.append([x, 2.98])
			shut.append([-1.45, 1.45])
		"heritage":
			for x: float in Building._bays(length - 4.0, 4.2):
				if absf(x) >= 11.0: shut.append([x - 1.12, x + 1.12]); doors.append([x, 3.40])
			shut.append([-2.0, 2.0]); shut.append([-length * .5 - .1, -length * .5 + .1]); shut.append([length * .5 - .1, length * .5 + .1])
		_:
			var i := 0
			for x: float in Building._bays(length, 3.3):
				if absf(x) < 1.8: continue
				if i % 2 == 0: shut.append([x - .86, x + .86]); doors.append([x, 2.68])
				else: shut.append([x - .78, x + .78])
				i += 1
			doors.sort_custom(func(a: Array, b: Array): return absf(a[0]) < absf(b[0]))
			shut.append([-1.12, 1.12]); shut.append([1.38, 1.84])      # (the way in; the letter box)
			if not doors.is_empty():                                     # (the station master's bell and first-aid box)
				var x: float = doors[0][0]; shut.append([x - 1.30, x + 1.30])
			shut.append([-length * .5 - .1, -length * .5 + .28]); shut.append([length * .5 - .28, length * .5 + .1])
	doors.sort_custom(func(a: Array, b: Array): return absf(a[0]) < absf(b[0]))
	shut.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	var free := []; var at: float = -length * .5
	for s: Array in shut:
		if s[0] - at > .5: free.append([at, s[0]])
		at = maxf(at, s[1])
	if length * .5 - at > .5: free.append([at, length * .5])
	return {shut = shut, doors = doors, free = free}

## Everything on a station's walls: [{kind, at: where (absolute), y, look, open}].
static func plan(world, station: Dictionary) -> Array:
	var out := []
	if off or station.get("platform_tracks", []).is_empty(): return out
	var graph = world.graph
	var road: String = station.platform_tracks[0]
	var floor_y: float = graph.position(road, preload("res://sim/berth_clearance.gd").heart(graph.edges[road])).y + 1.26
	for site: Dictionary in preload("res://game/station_building_places.gd").plans(world, station):
		if not Building.replaces(site.id): continue
		var kind: String = Building.style(station, site.id)
		if kind == "cabin": continue
		var up: float = clampf(floor_y - site.building.y, .45, 2.2)
		var back: float = site.footprint.y * .5 - (2.4 if kind not in ["large", "heritage"] else 0.0)
		var basis: Basis = site.basis * Basis(Vector3.UP, PI)
		for piece: Dictionary in wall(station, kind, site.footprint.x, hash("%s/walls" % site.id)):
			out.append({kind = piece.kind, at = Transform3D(basis, site.building + site.basis * Vector3(piece.x, up + piece.y, back + .012)), look = piece.look, open = false})
	return out

## One building's wall in its own frame: [{kind, x, y, look}].
static func wall(station: Dictionary, kind: String, length: float, seed_value: int) -> Array:
	var r := RandomNumberGenerator.new(); r.seed = seed_value
	var out := []
	var big := kind in ["large", "heritage"]
	var low: bool = not big and (kind == "halt" or Building.tamil(station))   # (a low roof over the veranda)
	var holes := openings(kind, length)
	var put := func(what: String, x: float, y := 0.0): out.append({kind = what, x = x, y = y, look = r.randi_range(0, 5)})
	# Plates over the doors, the station master nearest the booking hall.
	var rooms: Array = {"heritage": ["p_sm", "p_wait", "p_ladies", "p_rpf", "p_cloak", "p_parcel", "p_toilet"], "large": ["p_sm", "p_wait", "p_ladies", "p_rpf", "p_cloak", "p_parcel"], "halt": ["p_sm"]}.get(kind, ["p_sm", "p_wait", "p_parcel", "p_ladies"])
	for i in mini(rooms.size(), holes.doors.size()): put.call(rooms[i], holes.doors[i][0], (float(holes.doors[i][1]) + (.27 if big else .19)) - 1.5)
	if not big: put.call("p_booking", 0.0, (2.86 if low else 3.10) - 1.5)
	# Signs out from the wall over the way along the platform.
	if big:
		var hung := ["h_sm", "h_wait", "h_toilet", "h_enquiry", "h_cloak", "h_parcel", "h_toilet"]
		var side := 1.0 if r.randf() < .5 else -1.0
		for i in hung.size():
			var x: float = side * (5.0 + i * r.randf_range(5.5, 7.5)); side = -side
			var spot := _near(holes.free, x)
			if absf(spot) < length * .5 - 2.0: put.call(hung[i], spot)
	# From the middle outwards: first what everybody comes to read, then what every wall collects.
	var free: Array = holes.free.duplicate()
	free.sort_custom(func(a: Array, b: Array): return absf(a[0] + a[1]) < absf(b[0] + b[1]))
	var first: Array = {"large": ["w_chart", "w_times", "w_counter", "w_fares", "w_notice", "w_map", "w_help", "w_warn_a", "w_complain", "w_aid"], "heritage": ["w_chart", "w_times", "w_counter", "w_fares", "w_map", "w_notice", "w_help", "w_warn_a", "w_complain", "w_aid", "w_warn_b"],
		"halt": ["w_times", "w_fares", "w_notice"]}.get(kind, ["w_times", "w_fares", "w_notice", "w_warn_a", "w_complain", "w_chart"])
	for i in first.size() - 1:                                              # (neighbours do not hang in the same order)
		if r.randf() < .5: var t = first[i]; first[i] = first[i + 1]; first[i + 1] = t
	var rest := ["w_bills", "w_warn_b", "w_clean", "w_warn_d", "w_switch", "w_ticket", "w_spit", "w_warn_a", "w_bills", "w_foot", "w_help", "w_warn_c", "w_notice", "w_bridge", "w_smoke", "w_fire"]
	if big: rest.append_array(["w_cooler", "w_cooler", "w_switch", "w_fares"])
	if low: rest.erase("w_switch")
	if not preload("res://game/station_platform_civil.gd").has_bridge(station): rest.erase("w_bridge")
	var last := {}                                                          # kind -> [places]
	var most: float = {"large": .94, "heritage": .94, "halt": .80}.get(kind, .88)
	for slot: Array in free:
		var from: float = slot[0] + .06; var to: float = slot[1] - .06
		var mid: float = absf(from + to) * .5
		# (The wings' ends stay barer.)
		if first.is_empty() and r.randf() > lerpf(most, .55, clampf((mid - 14.0) / 40.0, 0.0, 1.0)): continue
		var line := []; var used := 0.0
		for turn in 6:
			var room := to - from - used
			var what := _choose(first, room, last, mid, 0.0, r)
			if what == "" or (first.size() < 3 and r.randf() < .3): what = _choose(rest, room, last, mid, 17.0, r)
			if what == "": break
			if first.has(what): first.erase(what)
			if not last.has(what): last[what] = []
			last[what].append((from + to) * .5); line.append(what); used += float(WIDE[what]) + .10
			if line.size() >= 2 and r.randf() < .4 and to - from < 3.0: break
		if line.is_empty(): continue
		var x := from + (to - from - used + .10) * r.randf_range(.3, .7)
		for what: String in line:
			var w: float = WIDE[what]; put.call(what, x + w * .5); x += w + .10
			if what in PAINTED and r.randf() < .45: put.call("w_spit", x - w * .5 - .10)
	# Pipes and cables over the windows, loudspeakers.
	if not low and kind != "heritage":
		for slot: Array in holes.free:
			var x: float = (slot[0] + slot[1]) * .5
			if absf(x) < length * .5 - 1.9 and slot[1] - slot[0] < 2.2: put.call("w_pipes", x)
	if big:
		for i in range(1, holes.free.size() - 1, 4): put.call("w_horn", (holes.free[i][0] + holes.free[i][1]) * .5)
	return out

static func _near(free: Array, x: float) -> float:
	var best := 0.0; var least := INF
	for slot: Array in free:
		var c: float = (slot[0] + slot[1]) * .5
		if absf(c - x) < least: least = absf(c - x); best = c
	return best

## One that fits and has not been seen within `apart` metres.
static func _choose(from: Array, room: float, last: Dictionary, mid: float, apart: float, r: RandomNumberGenerator) -> String:
	if from.is_empty(): return ""
	var begin: int = 0 if apart == 0.0 else r.randi_range(0, from.size() - 1)
	for i in from.size():
		var what: String = from[(begin + i) % from.size()]
		if float(WIDE[what]) > room: continue
		var clear := true
		for x: float in last.get(what, []): clear = clear and (apart > 0.0 and absf(absf(x) - mid) > apart)
		if clear or not last.has(what): return what
	return ""
