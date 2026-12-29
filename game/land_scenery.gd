extends RefCounted
## Working land and water beside the line (agent `land`, docs/land-scenery.md): the
## things that tell a rider which part of Kerala they are in. Rubber smallholdings in
## Kottayam's midland, Kanyakumari's hills and the hills by Wadakkanchery; arecanut
## (some carrying pepper) in tight groups by the houses; straw stacks, pump houses,
## scarecrows and duck flocks on the paddy; Chinese fishing nets on the backwaters by
## Kochi, Vaikom and Kollam; rice barges in Kuttanad; water hyacinth on still water;
## cut laterite stacked by midland house plots.
##
## Called once per detailed tile from game/kerala_scenery.gd `dress`, on a builder
## thread, before the chunk's own planting: blocks and trees placed here enter the
## tile's occupancy, so the gardens, groves and undergrowth planted afterwards keep out
## of them. Everything is seeded from absolute map metres (holdings on an absolute
## lattice, hashes of absolute positions), never from the tile's random stream, so a
## tile rebuilt after streaming or an origin shift is identical. Shared data is only
## read. Artistic reconstruction from land cover and region, not surveyed holdings.
##
## TRAIN_GAME_LAND_OFF=1 leaves all of it out (paired measurements); TRAIN_GAME_LAND_SKIP
## leaves single passes out.

const Sites := preload("res://game/coastal_station_sites.gd")
const Regions := preload("res://game/scenery_regions.gd")
const Cells := preload("res://game/spatial_batches.gd")
const Budget := preload("res://game/railway_render_budget.gd")
const Planting := preload("res://game/geographic_planting_site.gd")
const WaterSurface := preload("res://game/geographic_water_surface.gd")
const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")

const TREE_KINDS := ["land_rubber_tree", "land_areca_palm", "land_areca_pepper_palm"]
## Every model this module draws (read at start-up with the rest of the library).
const KINDS := ["land_rubber_tree", "land_areca_palm", "land_areca_pepper_palm", "land_hay_kuna",
	"land_pump_shed", "land_scarecrow", "land_duck_flock", "land_cheena_vala", "land_kettuvallam",
	"land_hyacinth_mat", "land_laterite_stack", "land_rubber_smokehouse"]
## Props: [visibility range m, casts a shadow]. Small things end early and cast none.
const PROPS := {
	"land_hay_kuna": [420.0, true], "land_pump_shed": [420.0, true], "land_scarecrow": [170.0, false],
	"land_duck_flock": [230.0, false], "land_cheena_vala": [900.0, true], "land_kettuvallam": [650.0, true],
	"land_hyacinth_mat": [210.0, false], "land_laterite_stack": [230.0, false], "land_rubber_smokehouse": [420.0, true]}

const MESH_RAIL := 60.0     # trees nearer the line than this are models (LOD + billboard hand-over); beyond, billboards
const RUBBER_MESH_RAIL := 42.0 # rubber: only the rows nearest the line are models (a block is hundreds of trees)
const MODEL_TREES := 300    # model trees a tile at most (rubber and areca together)
const HOLDING := 64.0       # rubber holding lattice, absolute metres
const HOLDING_REACH := 170.0
const ROW := 6.4            # rubber: between rows
const ALONG := 3.4          # rubber: along a row
const ARECA_STEP := 2.7
const Mats := preload("res://game/water_mat.gd")
const HYACINTH := 120       # hyacinth mats a tile at most

static var OFF := OS.get_environment("TRAIN_GAME_LAND_OFF") == "1"
## Measurements only: TRAIN_GAME_LAND_SKIP=rubber,areca,houses,fields,waters leaves those passes out
## (models: every tree a billboard; far: no billboard trees).
static var SKIP: PackedStringArray = OS.get_environment("TRAIN_GAME_LAND_SKIP").split(",", false)

# --- regions -------------------------------------------------------------------

## 0 below a, rising to 1 at b, 1 to c, falling to 0 at d.
static func _band(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))

## The line a merged chainage is on: -1 Kozhikode line (north of Ernakulam), 0 the
## coast line, 1 Kottayam, 2 Palakkad, 3 Nilambur, 4 Guruvayur, 5+ chords and legs.
static func line_of(s: float) -> int:
	if s < -20000.0: return -1
	return int(floor((s + 20000.0) / 400000.0))

## Kilometres along the line's own chainage.
static func line_km(s: float) -> float:
	var slot := line_of(s)
	return s / 1000.0 if slot <= 0 else (s - 400000.0 * slot) / 1000.0

## 0..1: rubber smallholding country. Kottayam's midland from Piravam Road to past
## Chengannur (the heartland: Ettumanoor, Kottayam, Changanassery, Tiruvalla's hills),
## Kanyakumari's western hills (Parassala, Kuzhithurai, Eraniel), lighter round
## Neyyattinkara, and the laterite hills by Wadakkanchery on the Thrissur-Shoranur line.
static func rubber_country(s: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	match slot:
		1: return maxf(.5 * _band(k, 24.0, 29.0, 40.0, 46.0), _band(k, 42.0, 47.0, 95.0, 104.0))
		0: return maxf(_band(k, 228.0, 234.0, 262.0, 270.0), .35 * _band(k, 212.0, 217.0, 228.0, 234.0))
		-1: return .55 * _band(-k, 76.0, 80.0, 98.0, 104.0)
	return 0.0

## 0..1: Kuttanad and the Vembanad shore: ducks, pump houses, rice barges.
static func kuttanad(s: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	match slot:
		0: return _band(k, 50.0, 56.0, 96.0, 103.0)
		1: return maxf(_band(k, 61.0, 66.0, 88.0, 94.0), .6 * _band(k, 29.0, 33.0, 40.0, 45.0))
	return 0.0

## 0..1: backwater shores with Chinese fishing nets: Kochi (Ernakulam to Aroor and
## Tripunithura), Vaikom on Vembanad, Kollam's Ashtamudi and Paravur lakes.
static func net_country(s: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	match slot:
		0: return maxf(_band(k, -6.0, -2.0, 15.0, 19.0), maxf(_band(k, 128.0, 132.0, 150.0, 154.0), .5 * _band(k, 158.0, 161.0, 166.0, 170.0)))
		1: return maxf(_band(k, -4.0, -1.0, 12.0, 16.0), .7 * _band(k, 29.0, 33.0, 40.0, 45.0))
		-1: return _band(-k, -4.0, -1.0, 10.0, 14.0)
	return 0.0

## 0..1: where rice barges lie at the banks (Kuttanad, Vembanad, Ashtamudi).
static func barge_country(s: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	if slot == 0: return maxf(_band(k, 30.0, 36.0, 100.0, 106.0), .7 * _band(k, 130.0, 134.0, 150.0, 154.0))
	if slot == 1: return maxf(_band(k, 28.0, 33.0, 45.0, 50.0), _band(k, 60.0, 65.0, 92.0, 96.0))
	return 0.0

## Share of houses with an areca group: everywhere in Kerala's gardens, most in the
## midland, least on the Alappuzha coast's sand; none in Tamil Nadu's open country.
static func areca_share(s: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	match slot:
		-1: return .55
		0:
			if k < 28.0: return .4
			if k < 104.0: return .38
			if k < 228.0: return .45
			return .35
		1: return .55
		2: return .32
		3: return .5
	return .35

## Share of houses beside the paddy with a straw stack: the Palakkad plain most.
static func hay_share(s: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	if slot == 2: return .55
	if slot == -1 and k > -82.0 and k < -48.0: return .4 # Thrissur's kole lands
	return .22 + .2 * kuttanad(s)

## 0..1: laterite midland (cut-block stacks by house plots).
static func laterite_country(s: float, ground: float) -> float:
	var slot := line_of(s); var k := line_km(s)
	var w := 0.0
	match slot:
		-1: w = .6
		1: w = .2 + .4 * rubber_country(s)
		0: w = .45 if k > 118.0 else .08
		_: w = .45
	return w * smoothstep(5.0, 14.0, ground)

# --- the pass --------------------------------------------------------------------

static func add(c) -> Dictionary:
	var counts := {rubber_holdings = 0, rubber = 0, areca = 0, pepper = 0, models = 0,
		hay = 0, pump = 0, scarecrow = 0, ducks = 0, nets = 0, barges = 0, hyacinth = 0, laterite = 0, smokehouse = 0}
	if OFF: return counts
	var out := {}
	if not SKIP.has("rubber"): _rubber(c, out, counts)
	if not SKIP.has("areca"): _areca(c, out, counts)
	if not SKIP.has("houses"): _houses(c, out, counts)
	if not SKIP.has("fields"): _fields(c, out, counts)
	if not SKIP.has("waters"): _waters(c, out, counts)
	_emit(c, out)
	c.root.set_meta("land_scenery", counts)
	# Where each kind stands (absolute map position of one of them), for tools/look.gd checks.
	var sites := {}
	for kind: String in out: sites[kind] = out[kind][out[kind].size() / 2].origin + c.origin
	c.root.set_meta("land_sites", sites)
	return counts

## Paddy or the open wet flats the ground draws as paddy: mapped farmland, or unmapped
## land that is the local floor (most of the line's paddy is not mapped as such).
static func _paddy(c, p: Vector2) -> bool:
	if p.x < 0 or p.y < 0 or p.x > 511 or p.y > 511: return false
	var land: int = c._class_at(p.x, p.y)
	return land == 2 or (land == 0 and c.open_flat(c._relief_at(p.x, p.y)) > .75)

static func _h(p: Vector2, salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x * 4.0), roundi(p.y * 4.0), salt)), 100000)) / 100000.0

static func _abs(c, p: Vector2) -> Vector2:
	return p + Vector2(c.origin.x, c.origin.z)

static func _put(out: Dictionary, kind: String, at: Vector3, angle: float, scale: Vector3 = Vector3.ONE) -> void:
	if not out.has(kind): out[kind] = []
	out[kind].append(Transform3D(Basis(Vector3.UP, angle).scaled_local(scale), at))

## Angle that turns a model's front (-Z) towards direction d (x, z).
static func _facing(d: Vector2) -> float:
	return atan2(-d.x, -d.y)

## Unit vector towards the nearest line (finite differences of its distance).
static func _to_rail(c, a: Vector2) -> Vector2:
	var dx: float = float(c.geo.nearest_rail(a.x + 1.0, a.y).distance) - float(c.geo.nearest_rail(a.x - 1.0, a.y).distance)
	var dz: float = float(c.geo.nearest_rail(a.x, a.y + 1.0).distance) - float(c.geo.nearest_rail(a.x, a.y - 1.0).distance)
	var g := Vector2(dx, dz)
	return -g.normalized() if g.length() > .01 else Vector2(0, -1)

## A tree's site: dry garden or plantation land in the tile, clear of the railway's
## boundary strip, stations, mapped rails, the lineside clearance, houses and roads.
## {} or {y, rail}.
static func _tree_site(c, p: Vector2, near_rail: float, room: float = 1.3) -> Dictionary:
	if p.x < 1.0 or p.y < 1.0 or p.x >= 511.0 or p.y >= 511.0: return {}
	var land: int = c._class_at(p.x, p.y)
	if land in [2, 4, 5, 8]: return {}
	if land in [6, 7] and not c.occupancy.clear(p, room + 1.0): return {}
	var a := _abs(c, p)
	var rail: Dictionary = c.geo.nearest_rail(a.x, a.y)
	if float(rail.distance) < near_rail or float(rail.distance) > Budget.CORRIDOR_WIDTH: return {}
	if Sites.contains(c.geo.station_sites, a.x, a.y, 12.0): return {}
	if c._near_mapped_rail(p, 9.0): return {}
	if c.geo.vegetation_clearance != null and not c.geo.vegetation_clearance.clear(a, 3.5): return {}
	if not c.occupancy.clear(p, room): return {}
	var y: float = Planting.height(c, p, .6)
	if not is_finite(y): return {}
	return {y = y, rail = rail}

## A prop's site on dry, level, unoccupied ground: the shared yard rules
## (kerala_scenery.dry_clear: 22 m + radius from the line, off water, roads, houses,
## stations, the clearance) and less than `fall` of slope over its footprint.
static func _prop_site(c, p: Vector2, radius: float, fall: float = .6) -> float:
	if not preload("res://game/kerala_scenery.gd").dry_clear(c, p, radius): return INF
	var lo := INF; var hi := -INF
	for d in [Vector2.ZERO, Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		var y: float = c._ground(p.x + d.x, p.y + d.y)
		lo = minf(lo, y); hi = maxf(hi, y)
	if hi - lo > fall: return INF
	return lo + (hi - lo) * .35

# --- rubber ------------------------------------------------------------------------

## Holdings on an absolute 64 m lattice; each chosen cell is a block of 1/4-1/3 ha
## in straight rows (6.4 by 3.4 m, about 460 trees a hectare) along the contour
## where the land slopes. A fifth are young (untapped-looking, smaller trees).
static func _rubber(c, out: Dictionary, counts: Dictionary) -> void:
	# Where the trees are mapped with their kinds the stands come with them (game/open_trackside.gd).
	if c.get("open") is Dictionary and c.open.get("kinds", false): return
	var o := Vector2(c.origin.x, c.origin.z)
	for gz in range(floori((o.y - 40.0) / HOLDING), floori((o.y + 552.0) / HOLDING) + 1):
		for gx in range(floori((o.x - 40.0) / HOLDING), floori((o.x + 552.0) / HOLDING) + 1):
			var cell := Vector2(gx, gz)
			var centre := (cell + Vector2(.5, .5)) * HOLDING + Vector2(_h(cell, 3) - .5, _h(cell, 5) - .5) * 14.0
			var local := centre - o
			if local.x < -46.0 or local.y < -46.0 or local.x > 558.0 or local.y > 558.0: continue
			var rail: Dictionary = c.geo.nearest_rail(centre.x, centre.y)
			if float(rail.distance) > HOLDING_REACH: continue
			var w := rubber_country(float(rail.s))
			if w <= 0.0 or _h(cell, 11) > w * .3: continue
			# Midland ground: not the paddy flats, the backwater, sand or town.
			var ground: float = c.geo.height_at(centre.x, centre.y)
			if ground < 4.0: continue
			var lc := local.clamp(Vector2.ZERO, Vector2(511, 511))
			if c._class_at(lc.x, lc.y) in [2, 4, 5, 6, 7, 8]: continue
			if c.open_flat(c._relief_at(lc.x, lc.y)) > .55: continue
			var grad := Vector2(c.geo.height_at(centre.x + 15.0, centre.y) - c.geo.height_at(centre.x - 15.0, centre.y),
				c.geo.height_at(centre.x, centre.y + 15.0) - c.geo.height_at(centre.x, centre.y - 15.0))
			var along := Vector2(-grad.y, grad.x).normalized() if grad.length() > .8 else Vector2.from_angle(_h(cell, 7) * PI)
			var across := Vector2(-along.y, along.x)
			var half := Vector2(HOLDING * .5 - 3.0 - _h(cell, 13) * 9.0, HOLDING * .5 - 3.0 - _h(cell, 17) * 9.0)
			var young := _h(cell, 19) < .2
			var trees := 0
			for i in range(-floori(half.x / ALONG), floori(half.x / ALONG) + 1):
				for j in range(-floori(half.y / ROW), floori(half.y / ROW) + 1):
					var at := centre + along * (i * ALONG) + across * (j * ROW + .4 * (_h(cell, 23 + i) - .5))
					var p := at - o
					var site := _tree_site(c, p, 18.0)
					if site.is_empty(): continue
					var key := Vector2(i, j) + cell * 100.0
					var angle := _facing(along) + (_h(key, 29) - .5) * .7
					var scale := Vector3.ONE * lerpf(.55, .72, _h(key, 31)) if young else \
						Vector3(lerpf(.9, 1.1, _h(key, 31)), lerpf(1.02, 1.28, _h(key, 37)), lerpf(.9, 1.1, _h(key, 41)))
					_tree(c, "land_rubber_tree", Vector3(p.x, float(site.y), p.y), angle, scale, float(site.rail.distance), counts)
					c.occupancy.add_road(p, p, .9)
					trees += 1
			if trees == 0: continue
			counts.rubber += trees; counts.rubber_holdings += 1
			if trees >= 6:
				# The block itself is taken: no garden trees or undergrowth between the rows.
				var ring := PackedVector2Array()
				for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					ring.append(centre - o + along * corner.x * (half.x + 1.2) + across * corner.y * (half.y + 1.5))
				c.occupancy.add_polygon(ring, 0.0)
			# A smoke shed with sheets drying, at the edge of some holdings, its front to the line.
			if trees >= 18 and _h(cell, 43) < .3:
				for side: float in [-1.0, 1.0]:
					var at := centre + across * side * (half.y + 6.0) + along * (_h(cell, 47) - .5) * half.x
					var p := at - o
					var y := _prop_site(c, p, 3.4)
					if not is_finite(y): continue
					_put(out, "land_rubber_smokehouse", Vector3(p.x, y, p.y), _facing(_to_rail(c, at)))
					c.occupancy.add_road(p, p, 3.6)
					counts.smokehouse += 1
					break

static func _tree(c, kind: String, at: Vector3, angle: float, scale: Vector3, rail_distance: float, counts: Dictionary) -> void:
	if rail_distance < (RUBBER_MESH_RAIL if kind == "land_rubber_tree" else MESH_RAIL) and int(counts.models) < MODEL_TREES and not SKIP.has("models"):
		c.library.place(kind, at, angle, scale)
		counts.models += 1
	elif not SKIP.has("far"):
		c.library.place_far(kind, at, angle, scale)

# --- areca ---------------------------------------------------------------------------

## Arecanut in tight groups beside the houses: two to four rows of three to six palms
## 2.7 m apart on the house's side or back, a share of them carrying pepper vines.
static func _areca(c, out: Dictionary, counts: Dictionary) -> void:
	# Where the canopy is mapped (game/open_trackside.gd) the palms are planted from it.
	if c.get("open") is Dictionary and not c.open.is_empty(): return
	for house: Dictionary in c.rendered_buildings:
		if str(house.tags.get("building", "")) in ["train_station", "station", "industrial", "warehouse", "commercial", "retail"]: continue
		var centre: Vector2 = house.centre
		var a := _abs(c, centre)
		var rail: Dictionary = c.geo.nearest_rail(a.x, a.y)
		if float(rail.distance) < 26.0 or float(rail.distance) > 200.0: continue
		var share := areca_share(float(rail.s))
		if line_of(float(rail.s)) == 2: share *= 1.0 - Regions.gap(a.x, a.y)
		if house.get("tamil", false) or _h(a, 53) > share: continue
		var ring: PackedVector2Array = house.ring
		if ring.size() < 3: continue
		var edge := (ring[1] - ring[0]).normalized()
		var other := Vector2(-edge.y, edge.x)
		var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
		for v in ring:
			var d := v - centre
			var q := Vector2(d.dot(edge), d.dot(other)); lo = lo.min(q); hi = hi.max(q)
		if hi.x - lo.x > 30.0 or hi.y - lo.y > 30.0: continue
		# One side of the house (hashed), the group starting 3.5 m beyond its wall.
		var side := posmod(hash(Vector2i(roundi(a.x), roundi(a.y))), 4)
		var dirs := [edge, -edge, other, -other]
		var out_dir: Vector2 = dirs[side]
		var run: Vector2 = Vector2(-out_dir.y, out_dir.x)
		var reach: float = [hi.x, -lo.x, hi.y, -lo.y][side]
		var rows := 2 + posmod(hash(a.x * 3.1), 2)
		var cols := 3 + posmod(hash(a.y * 1.7), 3)
		var pepper := .4 if line_of(float(rail.s)) in [-1, 1, 3] else .2
		for r in rows:
			for k in cols:
				var p := centre + out_dir * (reach + 3.5 + r * ARECA_STEP) + run * ((k - (cols - 1) * .5) * ARECA_STEP)
				var pa := _abs(c, p)
				p += Vector2(_h(pa, 59) - .5, _h(pa, 61) - .5) * .7
				var site := _tree_site(c, p, 20.0, 1.0)
				if site.is_empty(): continue
				# The homestead mix: a banana clump here and there among the areca.
				if _h(pa, 83) < .14:
					c.library.place("banana_clump", Vector3(p.x, float(site.y), p.y), _h(pa, 89) * TAU, Vector3.ONE * lerpf(.85, 1.15, _h(pa, 97)))
					c.occupancy.add_road(p, p, 1.0)
					continue
				var kind := "land_areca_pepper_palm" if _h(pa, 67) < pepper else "land_areca_palm"
				var w := lerpf(.9, 1.1, _h(pa, 71))
				_tree(c, kind, Vector3(p.x, float(site.y), p.y), _h(pa, 73) * TAU, Vector3(w, lerpf(.82, 1.2, _h(pa, 79)), w), float(site.rail.distance), counts)
				c.occupancy.add_road(p, p, .7)
				counts.areca += 1
				if kind == "land_areca_pepper_palm": counts.pepper += 1

# --- by the houses: straw stacks by the paddy, laterite blocks in the midland ------------

static func _houses(c, out: Dictionary, counts: Dictionary) -> void:
	for house: Dictionary in c.rendered_buildings:
		if counts.hay >= 7 and counts.laterite >= 3: return
		var centre: Vector2 = house.centre
		var a := _abs(c, centre)
		var rail: Dictionary = c.geo.nearest_rail(a.x, a.y)
		if float(rail.distance) < 30.0 or float(rail.distance) > 210.0: continue
		var radius := 0.0
		for v in house.ring: radius = maxf(radius, v.distance_to(centre))
		if radius > 16.0: continue
		# Paddy beside the house: a straw stack (sometimes two) in the yard towards it.
		if counts.hay < 7 and _h(a, 83) < hay_share(float(rail.s)):
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0 + _h(a, 89) * .7)
				if not _paddy(c, centre + d * (radius + 18.0)): continue
				var p := Vector2.ZERO; var y := INF
				for reach in [5.0, 8.0, 11.0, 14.0]:
					p = centre + d * (radius + reach + _h(a, 97) * 2.0)
					y = _prop_site(c, p, 2.4)
					if is_finite(y): break
				if not is_finite(y): continue
				var s := lerpf(.8, 1.15, _h(a, 101))
				_put(out, "land_hay_kuna", Vector3(p.x, y - .05, p.y), _h(a, 103) * TAU, Vector3(s, s * lerpf(.9, 1.1, _h(a, 107)), s))
				c.occupancy.add_road(p, p, 2.4); counts.hay += 1
				var q := p + Vector2(-d.y, d.x) * 5.2
				if _h(a, 109) < .4:
					var y2 := _prop_site(c, q, 2.4)
					if is_finite(y2):
						_put(out, "land_hay_kuna", Vector3(q.x, y2 - .05, q.y), _h(a, 113) * TAU, Vector3.ONE * s * .85)
						c.occupancy.add_road(q, q, 2.4); counts.hay += 1
				break
		# Midland: a stack of cut laterite by the plot (a wall or an extension to come).
		if counts.laterite < 3:
			var ground: float = c._ground(centre.x, centre.y)
			if _h(a, 127) < .16 * laterite_country(float(rail.s), ground):
				var d := Vector2.from_angle(_h(a, 131) * TAU)
				var p := centre + d * (radius + 3.5)
				var y := _prop_site(c, p, 2.8, .4)
				if is_finite(y):
					_put(out, "land_laterite_stack", Vector3(p.x, y, p.y), atan2(d.x, d.y) + PI * .5)
					c.occupancy.add_road(p, p, 3.0); counts.laterite += 1

# --- the paddy: pump houses on the canal bunds, scarecrows, ducks --------------------------

static func _fields(c, out: Dictionary, counts: Dictionary) -> void:
	var Kerala := preload("res://game/kerala_scenery.gd")
	var o := Vector2(c.origin.x, c.origin.z)
	# Pump houses: where a canal, drain or stream runs past paddy, on the bund between.
	for feature: Dictionary in c.tile_features:
		if counts.pump >= 2: break
		if feature.kind != "stream": continue
		if str(feature.tags.get("waterway", "")) not in ["canal", "drain", "ditch", "stream"]: continue
		for line in c._lines(feature.geometry):
			for i in range(1, line.size()):
				var a := Vector2(line[i - 1][0], line[i - 1][1]); var b := Vector2(line[i][0], line[i][1])
				var length := a.distance_to(b)
				if length < 12.0: continue
				var t := (b - a) / length; var n := Vector2(-t.y, t.x)
				var step := 0.0
				while step < length and counts.pump < 2:
					var p := a + t * step
					step += 30.0
					var ap := p + o
					var rail: Dictionary = c.geo.nearest_rail(ap.x, ap.y)
					if float(rail.distance) < 34.0 or float(rail.distance) > 220.0: continue
					if _h(ap, 137) > .1 + .45 * kuttanad(float(rail.s)): continue
					for side: float in [1.0, -1.0]:
						if not _paddy(c, p + n * side * 11.0) and not _paddy(c, p + n * side * 18.0): continue
						var at := p + n * side * 5.2
						var y := _prop_site(c, at, 2.2, .5)
						if not is_finite(y): continue
						# Its outlet (+Z) over the bund to the water.
						_put(out, "land_pump_shed", Vector3(at.x, y, at.y), atan2(-n.x * side, -n.y * side))
						c.occupancy.add_road(at, at, 2.8); counts.pump += 1
						break
	# Scarecrows in growing rice; duck flocks on flooded or harvested Kuttanad fields.
	for k in 90:
		if counts.scarecrow >= 3 and counts.ducks >= 2: break
		var p := Vector2(_h(o + Vector2(k, 0), 139), _h(o + Vector2(0, k), 149)) * 500.0 + Vector2(6, 6)
		if not _paddy(c, p): continue
		var a := p + o
		var rail: Dictionary = c.geo.nearest_rail(a.x, a.y)
		if float(rail.distance) < 30.0 or float(rail.distance) > 210.0: continue
		if Sites.contains(c.geo.station_sites, a.x, a.y, 10.0) or not c.occupancy.clear(p, 2.0): continue
		if c.geo.vegetation_clearance != null and not c.geo.vegetation_clearance.clear(a, 3.0): continue
		if not c.flora.is_empty() and float(preload("res://game/regional_flora.gd").at(c.flora, p.x, p.y).tn) > .5: continue
		var plot: Dictionary = Kerala.parcel(a)
		var stage: float = plot.stage
		var wet_or_cut := stage < .07 or stage > .9
		var duck_w := kuttanad(float(rail.s))
		if wet_or_cut and duck_w > 0.0 and counts.ducks < 2 and _h(a, 151) < duck_w and float(plot.edge) > 5.0:
			var clear := true
			for d in [Vector2(4.5, 0), Vector2(-4.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
				var q: Vector2 = p + d
				if not _paddy(c, q): clear = false
			if not clear: continue
			var y: float = c._ground(p.x, p.y)
			var angle := _h(a, 157) * TAU
			_put(out, "land_duck_flock", Vector3(p.x, y, p.y), angle)
			c.occupancy.add_road(p, p, 4.5); counts.ducks += 1
			# The duck herder with his umbrella and stick, at the flock's edge.
			if _h(a, 163) < .6:
				var hp := p + Vector2.from_angle(angle) * 5.5
				c.library.place("villager_umbrella", Vector3(hp.x, c._ground(hp.x, hp.y), hp.y), angle + PI * .5)
			continue
		if stage > .25 and stage < .88 and float(plot.edge) > 3.5 and counts.scarecrow < 3 and _h(a, 167) < .5:
			_put(out, "land_scarecrow", Vector3(p.x, c._ground(p.x, p.y) - .1, p.y), _facing(_to_rail(c, a)) + PI)
			c.occupancy.add_road(p, p, 1.0); counts.scarecrow += 1

# --- the water: Chinese nets, rice barges, water hyacinth ------------------------------------

static func _waters(c, out: Dictionary, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var nets_at: Array = []
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water": continue
		var kind := WaterSurface.kind_of(feature)
		if kind == WaterSurface.KIND_SEA: continue
		var level: float = feature.get("water_height", 0.0)
		var geometry: Dictionary = feature.geometry
		var polys: Array = geometry.coordinates if geometry.type == "MultiPolygon" else [geometry.coordinates]
		var small_pond := kind == WaterSurface.KIND_POND and _ring_area(polys) < 2500.0
		# Small ponds and canals are often choked with hyacinth from bank to bank.
		if (small_pond or kind == WaterSurface.KIND_CANAL) and not polys.is_empty() and not polys[0].is_empty():
			var first: Array = polys[0][0]
			var key := Vector2(first[0][0], first[0][1]) + o
			if not Mats.OFF and (kind == WaterSurface.KIND_CANAL or _h(key, 173) < .45): pass # game/water_mat.gd grows it over
			elif _h(key, 173) < (.45 if small_pond else .5):
				_carpet(c, out, counts, polys[0][0], geometry, level)
				continue
		for poly: Array in polys:
			if poly.is_empty(): continue
			var ring: Array = poly[0]
			for i in range(1, ring.size()):
				var a := Vector2(ring[i - 1][0], ring[i - 1][1]); var b := Vector2(ring[i][0], ring[i][1])
				var length := a.distance_to(b)
				if length < 2.0: continue
				var t := (b - a) / length
				var n := Vector2(-t.y, t.x)
				if not c._inside((a + b) * .5 + n * 2.0, geometry): n = -n # n points into the water
				var start := ceilf(_project(a + o, t) / 5.0) * 5.0 - _project(a + o, t)
				var s := start
				while s < length:
					var p := a + t * s
					s += 5.0
					var ap := p + o
					if p.x < 2 or p.y < 2 or p.x > 510 or p.y > 510: continue
					var rail: Dictionary = c.geo.nearest_rail(ap.x, ap.y)
					var rd := float(rail.distance)
					if rd < 16.0 or rd > 300.0: continue
					# Chinese nets: wide water off a low bank.
					if kind in [WaterSurface.KIND_BACKWATER, WaterSurface.KIND_RIVER] and counts.nets < 5 and rd > 40.0 \
							and _h(ap, 179) < .3 * net_country(float(rail.s)):
						if _net(c, out, p, n, t, geometry, level, nets_at): counts.nets += 1; continue
					# Rice barges at the bank of a canal or backwater.
					if kind != WaterSurface.KIND_POND and counts.barges < 1 and rd > 40.0 and _h(ap, 181) < .12 * barge_country(float(rail.s)):
						if _barge(c, out, p, n, t, geometry, level): counts.barges += 1; continue
					# Hyacinth drifts: clumped along still banks.
					# (A fringe along the bank: each mat's long side to the shore, overlapping the next.)
					if Mats.OFF and counts.hyacinth < HYACINTH and kind != WaterSurface.KIND_RIVER and _clump(ap) > .52:
						var scale := lerpf(.75, 1.25, _h(ap, 191))
						var at := p + n * lerpf(1.3, 2.0, _h(ap, 193)) * scale
						if _afloat(c, at, 1.4 * scale, geometry):
							_put(out, "land_hyacinth_mat", Vector3(at.x, level + WaterSurface.LIFT - .02, at.y), atan2(-t.y, t.x) + (_h(ap, 197) - .5) * .5, Vector3(scale, 1.0, scale))
							counts.hyacinth += 1

	if Mats.OFF: _canal_lines(c, out, counts)
	# What the mats keep off (game/water_mat.gd): each net's and barge's water, tile-local x, z, radius.
	var things := []
	for t: Transform3D in out.get("land_cheena_vala", []): things.append(Vector3(t.origin.x - t.basis.z.x * 10.0, t.origin.z - t.basis.z.z * 10.0, 12.0))
	for t: Transform3D in out.get("land_kettuvallam", []):
		for k in [-6.0, 0.0, 6.0]: things.append(Vector3(t.origin.x + t.basis.z.x * k, t.origin.z + t.basis.z.z * k, 5.0))
	if not things.is_empty(): c.root.set_meta("water_things", things)

## Hyacinth on the canals, drains and ditches mapped as lines (drawn as a ribbon about
## 2.4 m wide on the ground): long narrow mats along them where it has drifted in.
static func _canal_lines(c, out: Dictionary, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	for feature: Dictionary in c.tile_features:
		if counts.hyacinth >= HYACINTH: return
		if feature.kind != "stream" or str(feature.tags.get("waterway", "")) not in ["canal", "drain", "ditch"]: continue
		if feature.tags.get("tunnel", "no") != "no" or feature.tags.get("covered", "no") == "yes": continue
		if _h(Vector2(hash(str(feature.get("id", ""))) % 100000, 7), 211) > .65: continue
		for line in c._lines(feature.geometry):
			for i in range(1, line.size()):
				var a := Vector2(line[i - 1][0], line[i - 1][1]); var b := Vector2(line[i][0], line[i][1])
				var length := a.distance_to(b)
				if length < 1.0: continue
				var t := (b - a) / length
				var s := ceilf(_project(a + o, t) / 3.2) * 3.2 - _project(a + o, t)
				while s < length and counts.hyacinth < HYACINTH:
					var p := a + t * s
					s += 3.2
					if p.x < 2 or p.y < 2 or p.x > 510 or p.y > 510: continue
					var ap := p + o
					if _clump(ap) < .5: continue
					var rail: Dictionary = c.geo.nearest_rail(ap.x, ap.y)
					if float(rail.distance) < 16.0 or float(rail.distance) > 260.0 or c._near_mapped_rail(p, 10.0): continue
					if Sites.contains(c.geo.station_sites, ap.x, ap.y, 8.0): continue
					# Not where a road crosses (its deck or culvert stands over the canal).
					if not c.mapped_road_clearance.clear(p, 3.0): continue
					var wet := false
					for water in c.water_levels:
						if c._inside(p, water.geometry): wet = true; break
					if wet: continue
					var y: float = c._ground(p.x, p.y)
					if not is_finite(y) or wet_ground(c, p): continue
					_put(out, "land_hyacinth_mat", Vector3(p.x, y + .04, p.y), atan2(-t.y, t.x) + (_h(ap, 223) - .5) * .3, Vector3(.6, 1.0, .38))
					counts.hyacinth += 1

## A tile point standing in one of the tile's water polygons.
static func wet_ground(c, p: Vector2) -> bool:
	for water in c.water_levels:
		if c._inside(p, water.geometry): return true
	return false

static func _project(p: Vector2, t: Vector2) -> float:
	return p.dot(t)

## Broad patches along the banks (absolute noise): where hyacinth has drifted in.
static func _clump(p: Vector2) -> float:
	return .5 + .3 * sin(p.x * .021 + 1.7) * sin(p.y * .017 - .4) + .2 * sin(p.x * .053 - p.y * .047)

static func _ring_area(polys: Array) -> float:
	if polys.is_empty() or polys[0].is_empty(): return 0.0
	var ring: Array = polys[0][0]
	var area := 0.0
	for i in ring.size():
		var a: Array = ring[i]; var b: Array = ring[(i + 1) % ring.size()]
		area += float(a[0]) * float(b[1]) - float(b[0]) * float(a[1])
	return absf(area) * .5

## The whole footprint on open water: inside the polygon, clear of the railway (and its bridges).
static func _afloat(c, p: Vector2, radius: float, geometry: Dictionary) -> bool:
	for d in [Vector2.ZERO, Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		var q: Vector2 = p + d
		if q.x < 1 or q.y < 1 or q.x > 511 or q.y > 511: return false
		if not c._inside(q, geometry): return false
	var a := _abs(c, p)
	if float(c.geo.nearest_rail(a.x, a.y).distance) < 14.0 + radius or c._near_mapped_rail(p, 12.0 + radius): return false
	if Sites.contains(c.geo.station_sites, a.x, a.y, radius + 8.0): return false
	return true

static func _carpet(c, out: Dictionary, counts: Dictionary, ring: Array, geometry: Dictionary, level: float) -> void:
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for v in ring: lo = lo.min(Vector2(v[0], v[1])); hi = hi.max(Vector2(v[0], v[1]))
	lo = lo.max(Vector2(1, 1)); hi = hi.min(Vector2(511, 511))
	var y := lo.y + 1.5
	while y < hi.y and counts.hyacinth < HYACINTH:
		var x := lo.x + 2.0 + fposmod(y * .37, 1.8)
		while x < hi.x and counts.hyacinth < HYACINTH:
			var p := Vector2(x, y)
			var ap := _abs(c, p)
			if _afloat(c, p, 1.2, geometry):
				_put(out, "land_hyacinth_mat", Vector3(p.x, level + WaterSurface.LIFT - .02, p.y), _h(ap, 199) * TAU, Vector3(.85, 1.0, .85))
				counts.hyacinth += 1
			x += 4.0
		y += 2.6

## A Chinese net at a shore point p (n into the water): open water under the whole net
## (to 19 m out, 7 m either side), a low dry bank behind for the deck, spaced 22 m apart.
static func _net(c, out: Dictionary, p: Vector2, n: Vector2, t: Vector2, geometry: Dictionary, level: float, nets_at: Array) -> bool:
	for q: Vector2 in nets_at:
		if q.distance_to(p) < 22.0: return false
	for f in [4.0, 9.0, 14.0, 19.0]:
		for g in ([0.0] if f < 10.0 else [-7.0, 0.0, 7.0]):
			var q: Vector2 = p + n * f + t * g
			if q.x < 1 or q.y < 1 or q.x > 511 or q.y > 511 or not c._inside(q, geometry): return false
	var bank := p - n * 2.5
	if bank.x < 3 or bank.y < 3 or bank.x > 508 or bank.y > 508: return false
	if c._inside(bank, geometry) or c._class_at(bank.x, bank.y) in [4, 6, 7, 8]: return false
	var ground: float = c._ground(bank.x, bank.y)
	if ground < level - .3 or ground > level + 2.4: return false
	if not c.occupancy.clear(bank, 2.2): return false
	var a := _abs(c, p)
	if Sites.contains(c.geo.station_sites, a.x, a.y, 25.0) or c._near_mapped_rail(p + n * 10.0, 30.0): return false
	if c.geo.vegetation_clearance != null and not c.geo.vegetation_clearance.clear(a, 4.0): return false
	_put(out, "land_cheena_vala", Vector3(p.x, level, p.y), _facing(n))
	c.occupancy.add_road(p - n * 3.0, p + n * 1.0, 2.6)
	nets_at.append(p)
	return true

## A kettuvallam lying along the bank: its 18 m hull and 3.1 m beam on open water.
static func _barge(c, out: Dictionary, p: Vector2, n: Vector2, t: Vector2, geometry: Dictionary, level: float) -> bool:
	var centre := p + n * 2.6
	for along in [-9.5, -4.5, 0.0, 4.5, 9.5]:
		for across in [-1.7, 1.7]:
			var q: Vector2 = centre + t * along + n * across
			if q.x < 1 or q.y < 1 or q.x > 511 or q.y > 511 or not c._inside(q, geometry): return false
	var bank := p - n * 2.0
	if bank.x < 1 or bank.y < 1 or bank.x > 510 or bank.y > 510 or c._inside(bank, geometry): return false
	var ground: float = c._ground(bank.x, bank.y)
	if ground < level - .3 or ground > level + 2.2: return false
	var a := _abs(c, centre)
	if Sites.contains(c.geo.station_sites, a.x, a.y, 30.0) or c._near_mapped_rail(centre, 30.0): return false
	if float(c.geo.nearest_rail(a.x, a.y).distance) < 30.0: return false
	_put(out, "land_kettuvallam", Vector3(centre.x, level, centre.y), atan2(t.x, t.y))
	c.occupancy.add_road(centre - t * 9.0, centre + t * 9.0, 2.0)
	return true

# --- drawing ---------------------------------------------------------------------------

## The props in spatial MultiMesh batches (128 m cells), each kind its own range;
## only the larger ones cast shadows. (Trees go through the library, as the other trees.)
static func _emit(c, out: Dictionary) -> void:
	for kind: String in out:
		var spec: Array = PROPS[kind]
		for part: Dictionary in c.library.asset(kind):
			var transforms := []
			for placement: Transform3D in out[kind]: transforms.append(placement * part.transform)
			for group: Dictionary in Cells.split(transforms, 128.0).values():
				var InstanceBuffer := preload("res://game/instance_buffer.gd")
				var mm := InstanceBuffer.make(part.mesh, group.transforms, InstanceBuffer.seeds(group.transforms, group.origin))
				preload("res://game/draw_pace.gd").mesh(part.mesh)
				var node := MultiMeshInstance3D.new()
				node.name = "Land_" + kind
				node.set_meta("scenery_kind", kind)
				node.position = group.origin
				node.multimesh = mm
				node.visibility_range_end = float(spec[0])
				node.visibility_range_end_margin = 30.0
				node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(spec[1]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				c.root.add_child(node)
