extends RefCounted
## Where am I, for the scenery of the five new lines (docs/regional-scenery.md).
##
## All public functions take an absolute map position (x east, z south, metres:
## the frame of the route alignment and of every scenery chunk) and are safe on
## builder threads: the line files and data/routes/kerala_palakkad/ghat.json are
## read once, on first use, under a lock, and only read afterwards.
##
## Every function returns 0 / "" / false on the coast, Kottayam and Kozhikode
## lines (more than about 4 km from the new lines), so code that does nothing
## where they return that leaves the R106 map untouched. The Ernakulam chord is
## a new line but runs inside Ernakulam's town on the coast: it counts as coast.
##
## Positions on a line are found by the nearest point of its axis (line files'
## `alignment` [x, height, z] with `chainage`, the same samples the railway is
## built from). Split legs (line B through the ghat, slots 7-9) are mapped onto
## the main axis's chainage linearly between their diverge and converge points.

const LINE_ROOT := "res://data/routes/kerala_coast/lines/"
const GHAT := "res://data/routes/kerala_palakkad/ghat.json"
const CELL := 2048.0
const PAD := 4200.0 # segments are binned this far around themselves
const STEP := 80.0 # alignment decimation, metres (regions blend over hundreds)
const NEAR := 3000.0 # on_new_lines
const BLEND := 250.0 # half-width of soft region edges along a line
## The gap's gradient along the Palakkad line's chainage (gap(), tamil_country()):
## from just east of Palakkad Jn (44.3 km) to past Walayar (69.2 km); the built
## look from Kanjikode (57.9 km) to the border (69.4 km).
const GAP_FROM := 45000.0
const GAP_TO := 74000.0
const COUNTRY_FROM := 56000.0
const COUNTRY_TO := 69400.0
## Paired measurements only: TRAIN_GAME_GAP_OFF=1 draws the new lines as before the
## gap pass (the state border for flora and houses, no wind farms, no dry horizon,
## no avenues or coconut farms, even thinning), docs/palakkad-gap-scenery.md.
static var GAP_OFF := OS.get_environment("TRAIN_GAME_GAP_OFF") == "1"

## Line files of the new lines, with the switch that builds each. The Ernakulam
## chord is left out on purpose (see above).
const LINES := {
	"palakkad": "palakkad_line", "nilambur": "nilambur_line",
	"guruvayur": "guruvayur_line", "shoranur_chord": "shoranur_chord",
	"dindigul": "dindigul_line", "pollachi": "pollachi_line", "villupuram": "chennai_line"}
## Tamil Nadu as OSM maps it (tools/maps/dindigul_line.py border), used with line A or B built
## (docs/extension-plan.md 9e): the state's real border in place of the straight line at
## Walayar, so Kanniyakumari district (Nagercoil, on the coast too) and everything along line
## A take the Tamil Nadu look. With line A off it is not read and nothing changes.
const TAMIL_NADU := "res://data/terrain/tamil_nadu.json"
## The same to the state's northern end and Puducherry, read in its place with the railway into Chennai
## built (tools/maps/chennai_scenery.py border), and how dry the country is along that railway.
const TAMIL_NADU_CHENNAI := "res://data/terrain/tamil_nadu_chennai.json"
const CHENNAI_COUNTRY := "res://data/terrain/chennai_country.json"
static var _country := {} # line -> [km, dry, coconut rows]; empty without that railway
const TN_CELL := 250.0 # the border's value is sampled at these corners and blended between

static var _lock := Mutex.new()
static var _loaded := false
static var _built := -1 # the line switches the data was read for
# Axes: {id, line, slot, main_from, main_to, length} plus point/chainage arrays.
static var _axes: Array = []
static var _px: Array = [] # per axis PackedFloat32Array of x
static var _pz: Array = []
static var _ps: Array = [] # chainage (axis-local)
static var _bins := {} # Vector2i -> PackedInt32Array of (axis << 20 | index)
static var _stretches: Array = [] # {axis (index), start, end, kind, clearance}
static var _polygons := {} # tile feature id -> forest kind
static var _kinds := {} # ghat.json forest_kinds
static var _border_a := Vector2.ZERO
static var _border_n := Vector2.ZERO # unit normal pointing into Tamil Nadu
static var _bbox := Rect2()
static var _tn_rings: Array = [] # PackedVector2Array outer rings of Tamil Nadu (line A built)
static var _tn_holes: Array = []
static var _tn_cells := {} # Vector2i corner -> 0.0 / 1.0, filled as asked (under _tn_lock)
static var _tn_lock := Mutex.new()

# --- the contract -----------------------------------------------------------

## 0 in Kerala .. 1 well inside Tamil Nadu (the Walayar border, blended over ~250 m).
static func tamil_nadu(x: float, z: float) -> float:
	var near := _nearest(x, z)
	return _tn(x, z, near)

## 0..1 inside the Walayar reserve forest belt (ghat.json forest_stretches).
static func ghat_forest(x: float, z: float) -> float:
	return float(_forest(_nearest(x, z)).weight)

## "" or the ghat.json forest kind of the stretch there (kerala_deciduous,
## tn_dry_scrub, teak_plantation).
static func forest_kind(x: float, z: float) -> String:
	var forest := _forest(_nearest(x, z))
	return str(forest.kind) if float(forest.weight) > 0.01 else ""

## 0..1 along the Nilambur branch's teak belt (Tuvvur to Nilambur).
static func teak_country(x: float, z: float) -> float:
	return float(sample(x, z).teak)

## 0..1: the Palakkad Gap's drier plain, from about Parli eastwards, strongest in Tamil Nadu.
static func dry_plain(x: float, z: float) -> float:
	return float(sample(x, z).dry)

## 0..1: the Palakkad gap's dry country, gradual along the line (docs/palakkad-gap-scenery.md):
## nothing at Palakkad Jn, about 0.4 at Kanjikode, 0.9 at Walayar, all of it from
## Ettimadai on. What grows and the ground's colour follow it (game/regional_flora.gd),
## so the coast's gardens give way to Tamil Nadu's open country by degrees, not at
## the state border.
static func gap(x: float, z: float) -> float:
	return float(sample(x, z).east)

## 0..1: Tamil Nadu's built look (houses): the state east of the border, and before
## it eastern Palakkad's border villages (Tamil-speaking, many flat-roofed houses),
## rising from Kanjikode to about half at the border. Signs and shop boards keep to
## the state (tamil_nadu).
static func tamil_country(x: float, z: float) -> float:
	return float(sample(x, z).country)

## Within about 3 km of the Palakkad line (and its line B legs), the Nilambur and
## Guruvayur branches or the Shoranur chord.
static func on_new_lines(x: float, z: float) -> bool:
	for hit: Dictionary in _nearest(x, z):
		if float(hit.d) <= NEAR: return true
	return false

## Beside the Dindigul or the Pollachi line (or what is built with them), not the older lines.
static func on_extension(x: float, z: float) -> bool:
	var best := INF; var on := false
	for hit: Dictionary in _nearest(x, z):
		if float(hit.d) < best: best = float(hit.d); on = hit.line in EXTENSION or _country.has(hit.line)
	return on

# --- extras for this agent's own modules ------------------------------------

## The ghat.json kind of an OSM forest polygon in the tiles (feature id), or "".
static func polygon_kind(id: String) -> String:
	_ensure()
	return str(_polygons.get(id, ""))

## ghat.json's forest_kinds entry for a kind ({} if unknown).
static func kind_info(kind: String) -> Dictionary:
	_ensure()
	return _kinds.get(kind, {})

## The lineside clearance (metres from the nearer track kept free of trees and
## tall grass) of the forest stretch there, or 0 outside the ghat forest.
static func forest_clearance(x: float, z: float) -> float:
	var forest := _forest(_nearest(x, z))
	return float(forest.clearance) if float(forest.weight) > 0.01 else 0.0

## All of the above at once (one nearest-axis search): {tn, forest, kind,
## clearance, teak, dry, east (gap), country (tamil_country), coconut (irrigated
## coconut farms, 1 on the Coimbatore and Pollachi side), near}. For per-tile
## lattices (game/regional_flora.gd).
static func sample(x: float, z: float) -> Dictionary:
	var near := _nearest(x, z)
	var out := {tn = 0.0, forest = 0.0, kind = "", clearance = 0.0, teak = 0.0, dry = 0.0, east = 0.0, country = 0.0, coconut = 1.0, near = false}
	if near.is_empty():
		# Off the new lines: Tamil Nadu by its mapped border with line A built (the state's
		# look: signs, houses, road users) and its plain as dry as beside the lines, so that the
		# free camera flown away from the railway does not come to Kerala's coconut groves.
		if not _tn_rings.is_empty():
			out.tn = _tn_border(x, z); out.country = out.tn
			out.east = float(out.tn) * preload("res://game/geographic_horizon.gd").tamil_plain(x, z, 0.0)
			# (Coconut farms on the Pollachi side, as `_coconut` has them along the line.)
			if x > 60000.0: out.coconut = lerpf(1.0, (1.0 - smoothstep(125000.0, 165000.0, x)) * (1.0 - smoothstep(-50000.0, -25000.0, z)), float(out.east))
		return out
	out.tn = _tn(x, z, near)
	var nearest_d := INF; var nearest_s := 0.0
	var extension_d := INF; var extension := {}
	var forest := _forest(near)
	if float(forest.weight) > 0.01:
		out.forest = float(forest.weight); out.kind = str(forest.kind); out.clearance = float(forest.clearance)
	for hit: Dictionary in near:
		if float(hit.d) <= NEAR: out.near = true
		if _country.has(hit.line):
			out.dry = maxf(float(out.dry), _lateral(hit.d, 3000, 4000) * _on_country(hit.line, float(hit.s), 1))
			if float(hit.d) < extension_d: extension_d = float(hit.d); extension = hit
		elif hit.line == "nilambur":
			out.teak = maxf(float(out.teak), _lateral(hit.d, 2000, 3200) * smoothstep(37000.0, 46000.0, float(hit.s)))
		elif hit.line == "palakkad":
			out.dry = maxf(float(out.dry), _lateral(hit.d, 3000, 4000) * 0.6 * smoothstep(30000.0, 44000.0, float(hit.main_s)))
			if float(hit.d) < nearest_d: nearest_d = float(hit.d); nearest_s = float(hit.main_s)
		elif hit.line in EXTENSION:
			out.dry = maxf(float(out.dry), _lateral(hit.d, 3000, 4000) * _extension_dry(hit.line, float(hit.s)))
			if float(hit.d) < extension_d: extension_d = float(hit.d); extension = hit
	# The gradient along the line from the nearest of its axes: a line B leg's chainage
	# runs ahead of the main line's near where the leg leaves it.
	if nearest_d < INF and not GAP_OFF:
		var lateral := _lateral(nearest_d, 3000, 4000)
		out.east = lateral * smoothstep(GAP_FROM, GAP_TO, nearest_s)
		out.country = lateral * .55 * smoothstep(COUNTRY_FROM, COUNTRY_TO, nearest_s)
	if float(out.dry) > 0.0: out.dry = lerpf(float(out.dry), 1.0, maxf(float(out.tn), float(out.east)))
	if GAP_OFF: out.country = out.tn
	# Tamil Nadu is dry country, but for the wet corner west of the Aralvaimozhi gap.
	var arid := float(out.tn)
	if extension_d < nearest_d:
		out.coconut = _coconut(extension.line, float(extension.s))
		if _country.has(extension.line): arid *= _on_country(extension.line, float(extension.s), 1)
		elif extension.line in ["dindigul", "nagercoil_bypass"]: arid *= _past_the_gap(extension.line, float(extension.s))
		elif extension.line == "pollachi" and not GAP_OFF:
			out.east = maxf(float(out.east), _lateral(extension_d, 3000, 4000) * .8 * smoothstep(12000.0, 34000.0, float(extension.s)))
	out.east = maxf(float(out.east), arid)
	out.country = maxf(float(out.country), float(out.tn))
	return out

## The Dindigul and Pollachi lines and what is built with them.
const EXTENSION := ["dindigul", "nagercoil_bypass", "karur", "manamadurai", "tuticorin", "tiruchendur", "tenkasi", "pollachi", "podanur"]

## Whether this is one of them, or a line of the railway into Chennai.
static func of_extension(line: String) -> bool:
	if line in EXTENSION: return true
	if line == "": return false
	_ensure()
	return _country.has(line)

## Beside the railway into Chennai: how dry (1) or how full of coconut farms (2) it is there, by chennai_country.json.
static func _on_country(line: String, s: float, column: int) -> float:
	var rows: Array = _country[line]
	var km := s * .001
	for i in range(1, rows.size()):
		if km <= float(rows[i][0]):
			return lerpf(float(rows[i - 1][column]), float(rows[i][column]), clampf(inverse_lerp(float(rows[i - 1][0]), float(rows[i][0]), km), 0.0, 1.0))
	return float(rows[-1][column])

## 0 at Nagercoil (paddy, coconut and banana on both sides, the Ghats still to the
## north) .. 1 past Aralvaimozhi, where the line comes through the gap in the Ghats
## into their rain shadow.
static func _past_the_gap(line: String, s: float) -> float:
	return smoothstep(6000.0, 15000.0, s) if line == "dindigul" else 0.0

## How dry the plain beside one of them is, 0..1, by the metres along it.
static func _extension_dry(line: String, s: float) -> float:
	match line:
		"dindigul", "nagercoil_bypass": return _past_the_gap(line, s)
		"pollachi": return lerpf(.45, 1.0, smoothstep(12000.0, 38000.0, s))
	return 1.0

## Irrigated coconut farms: thick round Pollachi, thinning towards Palani; in the Vaigai's
## valley at Sholavandan; hardly any on the Tirunelveli and Virudhunagar plain, which is
## palmyra, thorn and open black-cotton land.
static func _coconut(line: String, s: float) -> float:
	if _country.has(line): return _on_country(line, s, 2)
	match line:
		"pollachi": return lerpf(1.0, .12, smoothstep(72000.0, 100000.0, s))
		"podanur": return 1.0
		"nagercoil_bypass": return 1.0
		"dindigul":
			return maxf(1.0 - smoothstep(9000.0, 15000.0, s), .55 * smoothstep(238000.0, 244000.0, s) * (1.0 - smoothstep(260000.0, 268000.0, s)))
	return 0.0

## Nearest point on each new line's axis within reach: [{axis, line, s, main_s, d}].
static func locate(x: float, z: float) -> Array:
	return _nearest(x, z)

# --- internals --------------------------------------------------------------

static func _lateral(d: float, full: float, none: float) -> float:
	return 1.0 - smoothstep(full, none, d)

static func _tn(x: float, z: float, near: Array) -> float:
	if not _tn_rings.is_empty(): return _tn_border(x, z)
	var gate := 0.0
	for hit: Dictionary in near:
		if _axes[hit.axis].line != "palakkad": continue
		gate = maxf(gate, _lateral(hit.d, 3000, 4000) * smoothstep(60000.0, 62000.0, float(hit.main_s)))
	if gate <= 0.0: return 0.0
	var side := (Vector2(x, z) - _border_a).dot(_border_n)
	return gate * smoothstep(-BLEND, BLEND, side)

## Inside Tamil Nadu's mapped border, 0..1 blended over one TN_CELL (line A built).
static func _tn_border(x: float, z: float) -> float:
	var fx := x / TN_CELL; var fz := z / TN_CELL
	var cx := floori(fx); var cz := floori(fz)
	var tx := fx - cx; var tz := fz - cz
	var a := _tn_corner(cx, cz); var b := _tn_corner(cx + 1, cz)
	var c := _tn_corner(cx, cz + 1); var d := _tn_corner(cx + 1, cz + 1)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)

## 0..1 in Tamil Nadu, blended over some kilometres: for the distant hills' colour (a
## sample every few hundred metres over the whole map, so on a coarse lattice). 0 with
## neither line of the extension built.
const FAR_CELL := 3000.0
static var _far_cells := {} # Vector2i corner -> 0.0 / 1.0 (under _tn_lock)
static func tamil_far(x: float, z: float) -> float:
	_ensure()
	if _tn_rings.is_empty(): return 0.0
	var fx := x / FAR_CELL; var fz := z / FAR_CELL
	var cx := floori(fx); var cz := floori(fz)
	return lerpf(lerpf(_far_corner(cx, cz), _far_corner(cx + 1, cz), fx - cx),
		lerpf(_far_corner(cx, cz + 1), _far_corner(cx + 1, cz + 1), fx - cx), fz - cz)

static func _far_corner(cx: int, cz: int) -> float:
	var key := Vector2i(cx, cz)
	_tn_lock.lock()
	var known = _far_cells.get(key)
	_tn_lock.unlock()
	if known != null: return known
	var v := _inside_tamil_nadu(Vector2(cx * FAR_CELL, cz * FAR_CELL))
	_tn_lock.lock()
	_far_cells[key] = v
	_tn_lock.unlock()
	return v

static func _inside_tamil_nadu(p: Vector2) -> float:
	for ring: PackedVector2Array in _tn_rings:
		if not Geometry2D.is_point_in_polygon(p, ring): continue
		for hole: PackedVector2Array in _tn_holes:
			if Geometry2D.is_point_in_polygon(p, hole): return 0.0
		return 1.0
	return 0.0

static func _tn_corner(cx: int, cz: int) -> float:
	var key := Vector2i(cx, cz)
	_tn_lock.lock()
	var known = _tn_cells.get(key)
	_tn_lock.unlock()
	if known != null: return known
	var v := _inside_tamil_nadu(Vector2(cx * TN_CELL, cz * TN_CELL))
	_tn_lock.lock()
	_tn_cells[key] = v
	_tn_lock.unlock()
	return v

static func _forest(near: Array) -> Dictionary:
	var out := {weight = 0.0, kind = "", clearance = 0.0}
	for hit: Dictionary in near:
		var lateral := _lateral(hit.d, 1300, 2200)
		if lateral <= 0.0: continue
		var s: float = hit.s
		var along := 0.0
		var kind := ""
		var share := 0.0
		var clearance := 0.0
		for stretch: Dictionary in _stretches:
			if stretch.axis != hit.axis: continue
			# Where a leg starts or ends inside the forest the forest runs on past its end.
			var rise := 1.0 if stretch.start <= 0.0 else smoothstep(stretch.start - BLEND, stretch.start + BLEND, s)
			var fall := 1.0 if stretch.end >= float(_axes[hit.axis].length) - 1.0 else 1.0 - smoothstep(stretch.end - BLEND, stretch.end + BLEND, s)
			var w := rise * fall
			along += w
			if w > share: share = w; kind = stretch.kind; clearance = stretch.clearance
		var weight := minf(1.0, along) * lateral
		if weight > float(out.weight): out = {weight = weight, kind = kind, clearance = clearance}
	return out

static func _nearest(x: float, z: float) -> Array:
	_ensure()
	if not _bbox.has_point(Vector2(x, z)): return []
	var list = _bins.get(Vector2i(floori(x / CELL), floori(z / CELL)))
	if list == null: return []
	var best := {} # axis -> hit
	for code: int in list:
		var axis := code >> 20
		var i := code & 0xFFFFF
		var xs: PackedFloat32Array = _px[axis]
		var zs: PackedFloat32Array = _pz[axis]
		var ax := xs[i]; var az := zs[i]; var bx := xs[i + 1]; var bz := zs[i + 1]
		var dx := bx - ax; var dz := bz - az
		var t := clampf(((x - ax) * dx + (z - az) * dz) / maxf(0.001, dx * dx + dz * dz), 0.0, 1.0)
		var ex := ax + dx * t - x; var ez := az + dz * t - z
		var d := sqrt(ex * ex + ez * ez)
		if best.has(axis) and float(best[axis].d) <= d: continue
		var ss: PackedFloat32Array = _ps[axis]
		best[axis] = {axis = axis, d = d, s = lerpf(ss[i], ss[i + 1], t)}
	var out := []
	for axis: int in best:
		var hit: Dictionary = best[axis]
		var info: Dictionary = _axes[axis]
		hit.line = info.line
		hit.main_s = hit.s if info.length_main <= 0.0 else lerpf(info.main_from, info.main_to, float(hit.s) / info.length)
		if hit.d <= PAD: out.append(hit)
	return out

static func _ensure() -> void:
	if _loaded and _built == _switches(): return
	_lock.lock()
	var want := _switches()
	if not _loaded or _built != want:
		# Switches change only in tests and tools, between builds. The switches the data is
		# for are set only once it is complete, and nothing counts as loaded meanwhile: a
		# caller on another thread waits here instead of reading half a reload (thread audit,
		# 10 December 2026; `_built` used to be set before `_load()`).
		_loaded = false
		_axes = []; _px = []; _pz = []; _ps = []; _bins = {}; _stretches = []
		_polygons = {}; _kinds = {}; _bbox = Rect2()
		_tn_rings = []; _tn_holes = []; _tn_cells = {}; _far_cells = {}; _country = {}
		_load()
		_built = want
		_loaded = true
	_lock.unlock()

static func _switches() -> int:
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	var bits := 1 if Kerala.branch_lines else 0
	for id: String in LINES: bits = bits * 2 + (1 if Kerala.switch_on(LINES[id]) else 0)
	return bits

static func _load() -> void:
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	var by_slot := {}
	for id: String in LINES:
		if not Kerala.branch_lines or not Kerala.switch_on(LINES[id]): continue
		var path: String = LINE_ROOT + id + ".json"
		if not FileAccess.file_exists(path): continue
		var line = Kerala.line_file(path)
		if not line is Dictionary: continue
		by_slot[int(line.slot)] = _add_axis(id, int(line.slot), line.alignment, line.chainage, float(line.length_m), 0.0, 0.0)
		for split: Dictionary in line.get("splits", []):
			by_slot[int(split.slot)] = _add_axis(id, int(split.slot), split.alignment, split.chainage,
				float(split.length_m), float(split.diverge_s), float(split.converge_s))
		# Lines built with it (line A's bypass and stubs): their own axes.
		# (The list grows as it is gone through: a companion's own come after it.)
		var companions: Array = (line.get("companions", []) as Array).duplicate()
		for companion in companions:
			var c = Kerala.line_file(LINE_ROOT + str(companion) + ".json")
			if not c is Dictionary: continue
			_add_axis(str(companion), int(c.slot), c.alignment, c.chainage, float(c.length_m), 0.0, 0.0)
			for more in c.get("companions", []):
				if not more in companions: companions.append(more)
		if id == "villupuram":
			var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHENNAI_COUNTRY))
			_country = table.lines
			for other: String in table.as: _country[other] = [[0.0] + (table.as[other] as Array)]
		# (the mapped border with either line of the extension built; read once)
		if id in ["dindigul", "pollachi"] and _tn_rings.is_empty() and FileAccess.file_exists(TAMIL_NADU):
			var whole: bool = Kerala.switch_on("chennai_line") and FileAccess.file_exists(TAMIL_NADU_CHENNAI)
			var tn: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TAMIL_NADU_CHENNAI if whole else TAMIL_NADU))
			for ring: Array in tn.get("rings", []): _tn_rings.append(PackedVector2Array(ring.map(func(q): return Vector2(float(q[0]), float(q[1])))))
			for ring: Array in tn.get("holes", []): _tn_holes.append(PackedVector2Array(ring.map(func(q): return Vector2(float(q[0]), float(q[1])))))
	if FileAccess.file_exists(GHAT) and by_slot.has(2):
		var ghat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GHAT))
		_kinds = ghat.get("forest_kinds", {})
		_polygons = ghat.get("forest_polygons", {})
		for stretch: Dictionary in ghat.get("forest_stretches", []):
			var slot := 2 if str(stretch.axis) == "main" else int(str(stretch.axis).trim_prefix("split"))
			if not by_slot.has(slot): continue
			var clearance: Array = stretch.get("clearance_m", [10, 15])
			_stretches.append({axis = by_slot[slot], start = float(stretch.start), end = float(stretch.end),
				kind = str(stretch.kind), clearance = float(clearance[-1])})
		# The state border: through the main line's crossing and line B's (where its
		# forest turns from Kerala's kind to Tamil Nadu's), Tamil Nadu on Coimbatore's side.
		var border: float = float(ghat.state_border[0].s)
		var a := _point(by_slot[2], border)
		var b := a + Vector2(-0.43, -0.9) # about NNE-SSW if line B's crossing is unknown
		for stretch: Dictionary in _stretches:
			if stretch.axis != by_slot[2] and stretch.kind == "tn_dry_scrub" and stretch.start > 0.0:
				b = _point(stretch.axis, stretch.start); break
		_border_a = a
		var along := (b - a).normalized()
		_border_n = Vector2(-along.y, along.x)
		var east := _point(by_slot[2], float(_axes[by_slot[2]].length))
		if (east - a).dot(_border_n) < 0.0: _border_n = -_border_n
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for axis in _axes.size():
		var xs: PackedFloat32Array = _px[axis]; var zs: PackedFloat32Array = _pz[axis]
		for i in xs.size() - 1:
			var cx0 := floori((minf(xs[i], xs[i + 1]) - PAD) / CELL); var cx1 := floori((maxf(xs[i], xs[i + 1]) + PAD) / CELL)
			var cz0 := floori((minf(zs[i], zs[i + 1]) - PAD) / CELL); var cz1 := floori((maxf(zs[i], zs[i + 1]) + PAD) / CELL)
			for cx in range(cx0, cx1 + 1):
				for cz in range(cz0, cz1 + 1):
					var key := Vector2i(cx, cz)
					if not _bins.has(key): _bins[key] = []
					_bins[key].append((axis << 20) | i)
			lo = Vector2(minf(lo.x, xs[i]), minf(lo.y, zs[i])); hi = Vector2(maxf(hi.x, xs[i]), maxf(hi.y, zs[i]))
	for key in _bins: _bins[key] = PackedInt32Array(_bins[key])
	if _axes.size() > 0: _bbox = Rect2(lo - Vector2(PAD, PAD), hi - lo + Vector2(PAD, PAD) * 2.0)

static func _add_axis(line: String, slot: int, alignment: Array, chainage: Array, length: float, main_from: float, main_to: float) -> int:
	var xs := PackedFloat32Array(); var zs := PackedFloat32Array(); var ss := PackedFloat32Array()
	var last := -INF
	for i in alignment.size():
		var s := float(chainage[i])
		if s - last < STEP and i < alignment.size() - 1: continue
		xs.append(float(alignment[i][0])); zs.append(float(alignment[i][2])); ss.append(s); last = s
	_axes.append({line = line, slot = slot, length = length, main_from = main_from, main_to = main_to,
		length_main = main_to - main_from})
	_px.append(xs); _pz.append(zs); _ps.append(ss)
	return _axes.size() - 1

static func _point(axis: int, s: float) -> Vector2:
	var xs: PackedFloat32Array = _px[axis]; var zs: PackedFloat32Array = _pz[axis]; var ss: PackedFloat32Array = _ps[axis]
	var i := clampi(ss.bsearch(s), 1, ss.size() - 1)
	var t := clampf((s - ss[i - 1]) / maxf(0.001, ss[i] - ss[i - 1]), 0.0, 1.0)
	return Vector2(lerpf(xs[i - 1], xs[i], t), lerpf(zs[i - 1], zs[i], t))
