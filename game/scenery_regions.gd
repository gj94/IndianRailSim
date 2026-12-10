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
	"guruvayur": "guruvayur_line", "shoranur_chord": "shoranur_chord"}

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
## clearance, teak, dry, east (gap), country (tamil_country), near}. For per-tile
## lattices (game/regional_flora.gd).
static func sample(x: float, z: float) -> Dictionary:
	var near := _nearest(x, z)
	var out := {tn = 0.0, forest = 0.0, kind = "", clearance = 0.0, teak = 0.0, dry = 0.0, east = 0.0, country = 0.0, near = false}
	if near.is_empty(): return out
	out.tn = _tn(x, z, near)
	var nearest_d := INF; var nearest_s := 0.0
	var forest := _forest(near)
	if float(forest.weight) > 0.01:
		out.forest = float(forest.weight); out.kind = str(forest.kind); out.clearance = float(forest.clearance)
	for hit: Dictionary in near:
		if float(hit.d) <= NEAR: out.near = true
		if hit.line == "nilambur":
			out.teak = maxf(float(out.teak), _lateral(hit.d, 2000, 3200) * smoothstep(37000.0, 46000.0, float(hit.s)))
		elif hit.line == "palakkad":
			out.dry = maxf(float(out.dry), _lateral(hit.d, 3000, 4000) * 0.6 * smoothstep(30000.0, 44000.0, float(hit.main_s)))
			if float(hit.d) < nearest_d: nearest_d = float(hit.d); nearest_s = float(hit.main_s)
	# The gradient along the line from the nearest of its axes: a line B leg's chainage
	# runs ahead of the main line's near where the leg leaves it.
	if nearest_d < INF and not GAP_OFF:
		var lateral := _lateral(nearest_d, 3000, 4000)
		out.east = lateral * smoothstep(GAP_FROM, GAP_TO, nearest_s)
		out.country = lateral * .55 * smoothstep(COUNTRY_FROM, COUNTRY_TO, nearest_s)
	if float(out.dry) > 0.0: out.dry = lerpf(float(out.dry), 1.0, maxf(float(out.tn), float(out.east)))
	if GAP_OFF: out.country = out.tn
	out.east = maxf(float(out.east), float(out.tn))
	out.country = maxf(float(out.country), float(out.tn))
	return out

## Nearest point on each new line's axis within reach: [{axis, line, s, main_s, d}].
static func locate(x: float, z: float) -> Array:
	return _nearest(x, z)

# --- internals --------------------------------------------------------------

static func _lateral(d: float, full: float, none: float) -> float:
	return 1.0 - smoothstep(full, none, d)

static func _tn(x: float, z: float, near: Array) -> float:
	var gate := 0.0
	for hit: Dictionary in near:
		if _axes[hit.axis].line != "palakkad": continue
		gate = maxf(gate, _lateral(hit.d, 3000, 4000) * smoothstep(60000.0, 62000.0, float(hit.main_s)))
	if gate <= 0.0: return 0.0
	var side := (Vector2(x, z) - _border_a).dot(_border_n)
	return gate * smoothstep(-BLEND, BLEND, side)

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
		var line = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not line is Dictionary: continue
		by_slot[int(line.slot)] = _add_axis(id, int(line.slot), line.alignment, line.chainage, float(line.length_m), 0.0, 0.0)
		for split: Dictionary in line.get("splits", []):
			by_slot[int(split.slot)] = _add_axis(id, int(split.slot), split.alignment, split.chainage,
				float(split.length_m), float(split.diverge_s), float(split.converge_s))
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
