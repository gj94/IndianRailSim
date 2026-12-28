extends RefCounted
## The shape of the land for the weather (9 Dec 2026, docs/wet-weather.md "The ground water map",
## "Where water stands and runs"). Presentation only. Worked out on a worker by
## game/weather_ground.gd from the elevation the scenery itself draws (the 32 m DEM tiles and
## its micro-relief, game/geographic_data.gd) and from the railway's earthworks
## (game/geographic_earthworks.gd: the formation, side drains in cuttings, embankments,
## bridges), and published as two maps the shaders read through weather_land(xz):
##   r  gather -1..1 (stored .5 + .5 g): + where water stands (hollows at 16-160 m and 128 m-1.3 km,
##      flats, valley floors, a cutting's side drains, an embankment's toe, under bridges),
##      - where it runs off (crowns, slopes, the formation)
##   g  flow 0..1: how much land drains through here (log of the contributing area: 200 m^2 .. 1 km^2):
##      rills, gullies, streams in spate
##   ba the downhill direction times the square root of the slope (tan, at most 1), stored .5 + .5 v
##      (gentle slopes, the common case, keep their direction in 8 bits)
## A near map (NEAR x NEAR texels of NEAR_TEXEL m: the rendered terrain's own 8 m grid, with
## the railway's earthworks) and a far one (FAR x FAR of FAR_TEXEL m, the DEM alone). Each is
## kept on a fixed lattice; when the camera has gone RECENTRE of its size from the centre it
## moves by whole texels, keeping the heights it has and working out only the new ones (the
## derived values are worked out again over the whole map: half a second on a worker).
const GeoData := preload("res://game/geographic_data.gd")
const Earthworks := preload("res://game/geographic_earthworks.gd")
const BridgeEnds := preload("res://game/bridge_end_banks.gd")
const Flyover := preload("res://game/flyover_works.gd")
const LandScript := preload("res://game/weather_ground_land.gd")

const NEAR := 256
const NEAR_TEXEL := 8.0
const FAR := 256
const FAR_TEXEL := 64.0
const RECENTRE := .25
## How far from the railway's reference line its earthworks shape the near map (m).
const RAIL_REACH := 70.0
## The two maps go to the GPU as one texture (global `weather_land_atlas`): near at x 0, far at x
## NEAR, each from row 0 (one sampler for both: every material that reads the maps binds it).
const LAND_ATLAS := Vector2i(NEAR + FAR, 256)

## RGBA8 tiles side by side in one image `w` x `h`: parts [bytes, n (square), x0], in order of x0
## and filling the width (rows copied whole: native copies, no per-byte loop).
static func pack_atlas(parts: Array, w: int, h: int) -> PackedByteArray:
	var out := PackedByteArray()
	var blank := {}
	for row in h:
		for part in parts:
			var bytes: PackedByteArray = part[0]
			var n: int = part[1]
			if row < n: out.append_array(bytes.slice(row * n * 4, (row + 1) * n * 4))
			else:
				if not blank.has(n):
					var z := PackedByteArray(); z.resize(n * 4); z.fill(0); blank[n] = z
				out.append_array(blank[n])
	assert(out.size() == w * h * 4)
	return out

## One level: heights on the lattice and what is derived from them.
class Level extends RefCounted:
	var n := 0
	var texel := 0.0
	var ix0 := 0
	var iz0 := 0
	var h := PackedFloat32Array()      # rendered ground height (NAN: not yet worked out)
	var edge := PackedFloat32Array()   # metres beyond the formation's edge (- on it); INF away from the railway
	var depth := PackedFloat32Array()  # natural ground - formation where the railway shapes it (+ cutting, - embankment)
	var bridge := PackedByteArray()    # 1 under or beside a bridge deck
	var log_area := PackedFloat32Array() # log10 of the area draining through (m^2)
	var bytes := PackedByteArray()     # RGBA8 as above
	var ready := false
	func _init(size: int, metres: float) -> void:
		n = size; texel = metres
		for arr in [h, edge, depth, log_area]: arr.resize(n * n)
		h.fill(NAN); edge.fill(INF); depth.fill(0.0); log_area.fill(0.0)
		bridge.resize(n * n); bridge.fill(0)
	func centre() -> Vector2:
		return Vector2((ix0 + n * .5) * texel, (iz0 + n * .5) * texel)
	## Decoded value at a place (field / graph frame): Vector4(gather, flow, downhill x, z).
	func value(p: Vector2) -> Vector4:
		var u := p.x / texel - ix0 - .5; var v := p.y / texel - iz0 - .5
		var c0 := clampi(floori(u), 0, n - 1); var r0 := clampi(floori(v), 0, n - 1)
		var c1 := mini(c0 + 1, n - 1); var r1 := mini(r0 + 1, n - 1)
		var fu := clampf(u - c0, 0.0, 1.0); var fv := clampf(v - r0, 0.0, 1.0)
		var out := Vector4()
		for ch in 4:
			var a := lerpf(bytes[(r0 * n + c0) * 4 + ch], bytes[(r0 * n + c1) * 4 + ch], fu)
			var b := lerpf(bytes[(r1 * n + c0) * 4 + ch], bytes[(r1 * n + c1) * 4 + ch], fu)
			out[ch] = lerpf(a, b, fv) / 255.0
		var v2 := Vector2(out.z * 2.0 - 1.0, out.w * 2.0 - 1.0)
		return Vector4(out.x * 2.0 - 1.0, out.y, v2.x * v2.length(), v2.y * v2.length())

## The worker's job (inputs written by the main thread only while no task runs).
class Job extends RefCounted:
	var geo                 # the scenery's terrain data (read only: segments, bins, formation)
	var roots: Array = []   # elevation roots after GeoData.ROOT, as geo.height_at reads them
	var place := Vector2.ZERO
	var near: Level
	var far: Level
	var changed := false    # new bytes this run
	var atlas := PackedByteArray() # both maps side by side (LAND_ATLAS), made on the worker
	var ms := 0.0
	var _dem := {}
	var _dem_order: Array = []
	var _coarse := {}
	var _coarse_order: Array = []
	func run() -> void:
		var t := Time.get_ticks_usec()
		changed = false
		if far == null: far = Level.new(FAR, FAR_TEXEL)
		if near == null: near = Level.new(NEAR, NEAR_TEXEL)
		if LandScript._follow(far, place):
			_heights(far, false)
			LandScript.derive(far, null)
			changed = true
		if LandScript._follow(near, place):
			_heights(near, true)
			LandScript.derive(near, far)
			changed = true
		if changed: atlas = LandScript.pack_atlas([[near.bytes, near.n, 0], [far.bytes, far.n, NEAR]], LAND_ATLAS.x, LAND_ATLAS.y)
		ms = (Time.get_ticks_usec() - t) * .001

	## Heights not yet worked out: the DEM (and on the near map its micro-relief and the
	## railway's earthworks, as the terrain is drawn).
	func _heights(level: Level, shaped: bool) -> void:
		var n := level.n
		var todo := PackedInt32Array()
		for k in n * n:
			if is_nan(level.h[k]): todo.append(k)
		if todo.is_empty(): return
		for k in todo:
			var x := (level.ix0 + k % n + .5) * level.texel; var z := (level.iz0 + k / n + .5) * level.texel
			var d := dem(x, z)
			level.h[k] = d + (GeoData.relief(x, z, d) if shaped else 0.0)
			level.edge[k] = INF; level.depth[k] = 0.0; level.bridge[k] = 0
		if shaped and geo != null: _railway(level, todo)

	## The railway's earthworks over the texels in `todo`, as GeoData.ground_at grades them.
	func _railway(level: Level, todo: PackedInt32Array) -> void:
		var n := level.n
		var wanted := PackedByteArray(); wanted.resize(n * n); wanted.fill(0)
		for k in todo: wanted[k] = 1
		var best_d := PackedFloat32Array(); best_d.resize(n * n); best_d.fill(INF)
		var best_h := PackedFloat32Array(); best_h.resize(n * n)
		var best_s := PackedFloat32Array(); best_s.resize(n * n)
		var best_plain := PackedByteArray(); best_plain.resize(n * n); best_plain.fill(0)
		var from := Vector2(level.ix0 * level.texel, level.iz0 * level.texel)
		var to := from + Vector2(n, n) * level.texel
		var seen := {}
		for cx in range(floori((from.x - RAIL_REACH) / GeoData.CELL), floori((to.x + RAIL_REACH) / GeoData.CELL) + 1):
			for cz in range(floori((from.y - RAIL_REACH) / GeoData.CELL), floori((to.y + RAIL_REACH) / GeoData.CELL) + 1):
				for index in geo.rail_bins.get(Vector2i(cx, cz), []):
					if seen.has(index): continue
					seen[index] = true
					var seg: Dictionary = geo.segments[index]
					var a := Vector2(seg.a.x, seg.a.z); var b := Vector2(seg.b.x, seg.b.z)
					var c0 := maxi(0, floori((minf(a.x, b.x) - RAIL_REACH) / level.texel) - level.ix0)
					var c1 := mini(n - 1, floori((maxf(a.x, b.x) + RAIL_REACH) / level.texel) - level.ix0)
					var r0 := maxi(0, floori((minf(a.y, b.y) - RAIL_REACH) / level.texel) - level.iz0)
					var r1 := mini(n - 1, floori((maxf(a.y, b.y) + RAIL_REACH) / level.texel) - level.iz0)
					if c1 < c0 or r1 < r0: continue
					var ab := b - a
					var len2 := maxf(.001, ab.length_squared())
					var s0: float = seg.s; var s1: float = seg.get("end_s", seg.s + a.distance_to(b))
					var plain: int = 1 if seg.get("depot", false) or seg.get("yard", false) else 0
					for row in range(r0, r1 + 1):
						var pz := (level.iz0 + row + .5) * level.texel
						for col in range(c0, c1 + 1):
							var k := row * n + col
							if wanted[k] == 0: continue
							var p := Vector2((level.ix0 + col + .5) * level.texel, pz)
							var along := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
							var d := p.distance_to(a + ab * along)
							if d < best_d[k]:
								best_d[k] = d; best_h[k] = lerpf(seg.a.y, seg.b.y, along); best_s[k] = lerpf(s0, s1, along); best_plain[k] = plain
		for k in todo:
			if best_d[k] > RAIL_REACH: continue
			var plain := best_plain[k] == 1
			var bridge: bool = not plain and not geo.bridge_at(best_s[k]).is_empty()
			var rail := {distance = best_d[k], height = best_h[k], s = best_s[k], bridge = bridge, depot = plain, yard = false}
			var width := 12.0 if plain else Earthworks.half_width(geo.formation_bins, best_s[k])
			var cut_width := -1.0 if plain else Earthworks.cut_half_width(geo.formation_bins, best_s[k])
			var natural := level.h[k]
			level.h[k] = Earthworks.grade(natural, rail, width, cut_width)
			var at_x := (level.ix0 + k % n + .5) * level.texel; var at_z := (level.iz0 + k / n + .5) * level.texel
			level.h[k] = BridgeEnds.ground(geo, at_x, at_z, Flyover.ground(geo, at_x, at_z, level.h[k], natural), natural)
			# The formation's edge as grade() narrows it in a cutting.
			if cut_width >= 0.0 and cut_width < width and not bridge: width = lerpf(width, cut_width, smoothstep(.5, 2.5, natural - (best_h[k] - .15)))
			level.edge[k] = best_d[k] - width
			level.depth[k] = natural - (best_h[k] - .15)
			level.bridge[k] = 1 if bridge else 0

	## The DEM as GeoData.height_at reads it, without the micro-relief (its own cache: workers
	## never share one).
	func dem(x: float, z: float) -> float:
		var key := Vector2i(floori(x / 4096), floori(z / 4096))
		if not _dem.has(key):
			var path := GeoData.ROOT + "elevation/%d_%d.bin" % [key.x, key.y]
			for root: String in roots:
				if not FileAccess.file_exists(path): path = root + "elevation/%d_%d.bin" % [key.x, key.y]
			var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
			if bytes.size() != 4 + 129 * 129 * 2: bytes = PackedByteArray()
			_dem[key] = bytes
			_dem_order.append(key)
			if _dem_order.size() > 40: _dem.erase(_dem_order.pop_front())
		var bytes: PackedByteArray = _dem[key]
		if bytes.is_empty(): return _coarse_height(x, z)
		var local := Vector2(x - key.x * 4096, z - key.y * 4096) / 32.0
		var col := clampi(floori(local.x), 0, 127); var row := clampi(floori(local.y), 0, 127)
		var a := _h(bytes, col, row, 129); var b := _h(bytes, col + 1, row, 129)
		var c := _h(bytes, col, row + 1, 129); var d := _h(bytes, col + 1, row + 1, 129)
		return lerpf(lerpf(a, b, local.x - col), lerpf(c, d, local.x - col), local.y - row)

	func _coarse_height(x: float, z: float) -> float:
		var key := Vector2i(floori(x / 8192), floori(z / 8192))
		if not _coarse.has(key):
			var path := GeoData.HORIZON + "%d_%d.bin" % [key.x, key.y]
			var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
			_coarse[key] = bytes if bytes.size() == 4 + 65 * 65 * 2 else PackedByteArray()
			_coarse_order.append(key)
			if _coarse_order.size() > 16: _coarse.erase(_coarse_order.pop_front())
		var bytes: PackedByteArray = _coarse[key]
		if bytes.is_empty(): return 0.0
		var local := Vector2(x - key.x * 8192, z - key.y * 8192) / 128.0
		var col := clampi(floori(local.x), 0, 63); var row := clampi(floori(local.y), 0, 63)
		var a := _c(bytes, col, row); var b := _c(bytes, col + 1, row)
		var c := _c(bytes, col, row + 1); var d := _c(bytes, col + 1, row + 1)
		return lerpf(lerpf(a, b, local.x - col), lerpf(c, d, local.x - col), local.y - row)

	static func _h(bytes: PackedByteArray, x: int, z: int, w: int) -> float:
		var value := bytes.decode_u16(4 + (z * w + x) * 2)
		return (value - 65536 if value >= 32768 else value) * .1
	static func _c(bytes: PackedByteArray, x: int, z: int) -> float:
		var value := bytes.decode_s16(4 + (z * 65 + x) * 2)
		return 0.0 if value == -32768 else value * .1

## Moves a level to follow `place` (heights shifted by whole texels; the new ones NAN). True when
## it needs working out (first time, or moved).
static func _follow(level: Level, place: Vector2) -> bool:
	var want_x := floori(place.x / level.texel) - level.n / 2
	var want_z := floori(place.y / level.texel) - level.n / 2
	if not level.ready:
		level.ix0 = want_x; level.iz0 = want_z
		level.ready = true
		return true
	var off := place - level.centre()
	var limit := RECENTRE * level.n * level.texel
	if absf(off.x) <= limit and absf(off.y) <= limit: return false
	var dx := want_x - level.ix0; var dz := want_z - level.iz0
	var n := level.n
	if absi(dx) >= n or absi(dz) >= n:
		level.h.fill(NAN)
	else:
		level.h = _shifted(level.h, n, dx, dz, NAN)
		level.edge = _shifted(level.edge, n, dx, dz, INF)
		level.depth = _shifted(level.depth, n, dx, dz, 0.0)
		var bsrc := level.bridge
		var bdst := PackedByteArray(); bdst.resize(n * n); bdst.fill(0)
		for row in n:
			var sr := row + dz
			if sr < 0 or sr >= n: continue
			for col in range(maxi(0, -dx), mini(n, n - dx)): bdst[row * n + col] = bsrc[sr * n + col + dx]
		level.bridge = bdst
	level.ix0 = want_x; level.iz0 = want_z
	return true

static func _shifted(src: PackedFloat32Array, n: int, dx: int, dz: int, fill: float) -> PackedFloat32Array:
	var dst := PackedFloat32Array(); dst.resize(n * n); dst.fill(fill)
	for row in n:
		var sr := row + dz
		if sr < 0 or sr >= n: continue
		for col in range(maxi(0, -dx), mini(n, n - dx)): dst[row * n + col] = src[sr * n + col + dx]
	return dst

## Works out gather, flow and the downhill slope of a level from its heights (and the far level's
## flow, which reaches beyond the near map's edge), and encodes them.
static func derive(level: Level, far: Level) -> void:
	var n := level.n
	var t := level.texel
	var h := level.h
	# A summed-area table: the mean height round each texel at three scales.
	var sat := PackedFloat64Array(); sat.resize((n + 1) * (n + 1)); sat.fill(0.0)
	for row in n:
		var run := 0.0
		for col in n:
			run += h[row * n + col]
			sat[(row + 1) * (n + 1) + col + 1] = sat[row * (n + 1) + col + 1] + run
	var radii := [2, 6, 20]
	# Typical relief at each scale: hollows of this depth count fully.
	var depths := [.4, 1.0, 3.0] if t < 20.0 else [2.5, 6.0, 15.0]
	var weights := [.30, .40, .30]
	# Slope (central differences) and the flow: each texel drains to its steepest lower neighbour.
	var gx := PackedFloat32Array(); gx.resize(n * n)
	var gz := PackedFloat32Array(); gz.resize(n * n)
	for row in n:
		for col in n:
			var k := row * n + col
			var l := h[k - 1] if col > 0 else h[k]; var r := h[k + 1] if col < n - 1 else h[k]
			var u := h[k - n] if row > 0 else h[k]; var d := h[k + n] if row < n - 1 else h[k]
			gx[k] = (r - l) / (t * (2.0 if col > 0 and col < n - 1 else 1.0))
			gz[k] = (d - u) / (t * (2.0 if row > 0 and row < n - 1 else 1.0))
	# On the far map the flow is routed over the land with its depressions filled (priority flood),
	# so streams run on through hollows and pits to the map's edge as real ones do; the hollows
	# themselves still gather (from the heights as they are). The near map's own rills stop in
	# its pits (puddles), and take the far map's streams.
	var hr := h if far != null else _filled(h, n)
	var order := PackedInt64Array(); order.resize(n * n)
	for k in n * n: order[k] = (int((hr[k] + 2000.0) * 1000.0) << 20) | k
	order.sort()
	var acc := PackedFloat32Array(); acc.resize(n * n); acc.fill(1.0)
	for i in range(n * n - 1, -1, -1):
		var k := order[i] & 0xfffff
		var row := k / n; var col := k % n
		var best := -1; var drop := 0.0
		for dz in range(-1, 2):
			var rr := row + dz
			if rr < 0 or rr >= n: continue
			for dx in range(-1, 2):
				var cc := col + dx
				if (dx == 0 and dz == 0) or cc < 0 or cc >= n: continue
				var m := rr * n + cc
				var fall := (hr[k] - hr[m]) / (1.4142 if dx != 0 and dz != 0 else 1.0)
				if fall > drop: drop = fall; best = m
		if best >= 0: acc[best] += acc[k]
	var cell := t * t
	# The area draining through each texel (log10 m^2), its channel widened a texel either side
	# with a little falloff: D8 draws a rill one texel wide and ragged on gentle ground.
	var own := PackedFloat32Array(); own.resize(n * n)
	for k in n * n: own[k] = log(acc[k] * cell) / log(10.0)
	var wide := own.duplicate()
	for row in n:
		for col in n:
			var k := row * n + col
			var best := own[k]
			for dz in range(-1, 2):
				var rr := row + dz
				if rr < 0 or rr >= n: continue
				for dx in range(-1, 2):
					var cc := col + dx
					if cc < 0 or cc >= n: continue
					best = maxf(best, own[rr * n + cc] - .35)
			wide[k] = best
	# Flow starts where more than a few texels drain through (a texel of the far map is itself
	# 4096 m^2: that alone is no stream).
	var flow_from := maxf(2.3, log(cell * 4.0) / log(10.0))
	level.bytes.resize(n * n * 4)
	for row in n:
		for col in n:
			var k := row * n + col
			var hollow := 0.0
			for i in 3:
				var rad: int = radii[i]
				var c0 := maxi(0, col - rad); var c1 := mini(n, col + rad + 1)
				var r0 := maxi(0, row - rad); var r1 := mini(n, row + rad + 1)
				var sum := sat[r1 * (n + 1) + c1] - sat[r0 * (n + 1) + c1] - sat[r1 * (n + 1) + c0] + sat[r0 * (n + 1) + c0]
				var mean := sum / float((c1 - c0) * (r1 - r0))
				var dh := (mean - h[k]) / float(depths[i])
				hollow += float(weights[i]) * dh / sqrt(1.0 + dh * dh) # tanh-like, -1..1
			var tan := sqrt(gx[k] * gx[k] + gz[k] * gz[k])
			var area := wide[k]
			if far != null and far.ready and not far.log_area.is_empty():
				var p := Vector2((level.ix0 + col + .5) * t, (level.iz0 + row + .5) * t)
				var far_area := _far_area(far, p)
				if far_area > log(far.texel * far.texel * 4.0) / log(10.0): area = maxf(area, far_area - .3) # the far map sees the land beyond the near map's edge
			level.log_area[k] = area
			var flow := smoothstep(flow_from, 6.0, area)
			var flat := 1.0 - smoothstep(.02, .15, tan)
			var gather := hollow * .9 + (flat - .5) * .35 - smoothstep(.12, .6, tan) * .45 + flow * .25
			# The railway's own shapes (near map): the formation sheds, a cutting's side drains and an
			# embankment's toe gather, water stands under a bridge's deck.
			var e := level.edge[k]
			if e < INF:
				var dep := level.depth[k]
				if level.bridge[k] == 1: gather = maxf(gather, .45)
				elif e < 0.0: gather = minf(gather, -.85)
				elif dep > 1.0 and e < Earthworks.DRAIN_WIDTH + 2.5: gather = maxf(gather, .95 * smoothstep(Earthworks.DRAIN_WIDTH + 2.5, Earthworks.DRAIN_WIDTH, e))
				elif dep < -.8:
					var toe := -dep * 2.0
					gather = maxf(gather, .6 * (1.0 - smoothstep(2.0, 6.0, absf(e - toe - 1.0))))
			gather = clampf(gather, -1.0, 1.0)
			var s := sqrt(minf(tan, 1.0)) # stored as its square root: gentle slopes keep their direction
			var dirx := -gx[k] / tan if tan > 1e-5 else 0.0
			var dirz := -gz[k] / tan if tan > 1e-5 else 0.0
			level.bytes[k * 4] = int(clampf(.5 + .5 * gather, 0.0, 1.0) * 255.0 + .5)
			level.bytes[k * 4 + 1] = int(flow * 255.0 + .5)
			level.bytes[k * 4 + 2] = int(clampf(.5 + .5 * dirx * s, 0.0, 1.0) * 255.0 + .5)
			level.bytes[k * 4 + 3] = int(clampf(.5 + .5 * dirz * s, 0.0, 1.0) * 255.0 + .5)

## Heights with every depression filled to its spill point plus a millimetre a texel (priority
## flood from the map's edge, Barnes et al. 2014), for routing flow.
static func _filled(h: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var hf := h.duplicate()
	var done := PackedByteArray(); done.resize(n * n); done.fill(0)
	var heap := PackedInt64Array(); heap.resize(n * n)
	var size := 0
	for k in n * n:
		var row := k / n; var col := k % n
		if row == 0 or col == 0 or row == n - 1 or col == n - 1:
			done[k] = 1
			size = _push(heap, size, (int((hf[k] + 2000.0) * 1000.0) << 20) | k)
	while size > 0:
		var top := heap[0]
		size -= 1
		if size > 0:
			heap[0] = heap[size]
			_sift_down(heap, size)
		var k := top & 0xfffff
		var row := k / n; var col := k % n
		var base := hf[k]
		for dz in range(-1, 2):
			var rr := row + dz
			if rr < 0 or rr >= n: continue
			for dx in range(-1, 2):
				var cc := col + dx
				if cc < 0 or cc >= n: continue
				var m := rr * n + cc
				if done[m] == 1: continue
				done[m] = 1
				if hf[m] <= base: hf[m] = base + .001
				size = _push(heap, size, (int((hf[m] + 2000.0) * 1000.0) << 20) | m)
	return hf

static func _push(heap: PackedInt64Array, size: int, key: int) -> int:
	var i := size
	heap[i] = key
	while i > 0:
		var parent := (i - 1) >> 1
		if heap[parent] <= key: break
		heap[i] = heap[parent]; heap[parent] = key
		i = parent
	return size + 1

static func _sift_down(heap: PackedInt64Array, size: int) -> void:
	var i := 0
	var key := heap[0]
	while true:
		var l := i * 2 + 1
		if l >= size: break
		var c := l
		if l + 1 < size and heap[l + 1] < heap[l]: c = l + 1
		if heap[c] >= key: break
		heap[i] = heap[c]; heap[c] = key
		i = c

static func _far_area(far: Level, p: Vector2) -> float:
	var u := p.x / far.texel - far.ix0 - .5; var v := p.y / far.texel - far.iz0 - .5
	var c0 := clampi(floori(u), 0, far.n - 1); var r0 := clampi(floori(v), 0, far.n - 1)
	var c1 := mini(c0 + 1, far.n - 1); var r1 := mini(r0 + 1, far.n - 1)
	var fu := clampf(u - c0, 0.0, 1.0); var fv := clampf(v - r0, 0.0, 1.0)
	var a := far.log_area
	return lerpf(lerpf(a[r0 * far.n + c0], a[r0 * far.n + c1], fu), lerpf(a[r1 * far.n + c0], a[r1 * far.n + c1], fu), fv)
