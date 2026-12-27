extends RefCounted
## What grows beside the five new lines (docs/regional-scenery.md): the Palakkad
## plain's palmyras, Tamil Nadu's dry open country, the Walayar ghat's forest and
## the Nilambur teak. Called from game/geographic_scenery_chunk.gd on the builder
## threads.
##
## A tile's `field` is a 5 x 5 lattice of game/scenery_regions.gd samples (128 m
## apart, blended between). Where every sample is plain coast the field is empty
## and every function here returns at once without touching the tile's random
## numbers: the coast, Kottayam and Kozhikode tiles are built exactly as before.
const Regions := preload("res://game/scenery_regions.gd")
const N := 5
static var _old := OS.get_environment("TRAIN_GAME_OLD_FLORA") == "1"

## Species built by tools/blender/build_regional_flora.py (scenery_library.gd TREES).
const PALMYRA := "palmyra_palm"
const NEEM := "neem_tree"
const THORN := "thorn_scrub"
const TEAK := "teak_tree"
const BAMBOO := "bamboo_clump"
const PALMS := ["coconut_palm", "young_palm", "tf3_KL_LS_Coconut_Leaning_B"]
const BROADLEAF := ["mango_tree", "rain_tree", "tree_small_02"]
## Crowns kept out of the first 22 m beside the line (as the coast's palms).
const TALL := [PALMYRA, NEEM, TEAK, BAMBOO, "rain_tree", "tree_small_02"]

## The tile's lattice, or {} on plain coast. `size` is the tile's edge (512 m).
static func field(origin: Vector3, size: float = 512.0) -> Dictionary:
	# Paired measurements only: TRAIN_GAME_OLD_FLORA=1 builds every tile as the coast (R106).
	if _old: return {}
	var tn := PackedFloat32Array(); var forest := PackedFloat32Array(); var teak := PackedFloat32Array()
	var dry := PackedFloat32Array(); var clearance := PackedFloat32Array(); var kinds: Array = []
	var coconut := 0.0
	var any := false
	var step := size / float(N - 1)
	for j in N:
		for i in N:
			var s := Regions.sample(origin.x + i * step, origin.z + j * step)
			# `tn` here is the gap's dry country (scenery_regions.gap): Tamil Nadu's
			# flora and ground arrive gradually from Palakkad Jn to Walayar.
			tn.append(s.east); forest.append(s.forest); teak.append(s.teak); dry.append(s.dry)
			clearance.append(s.clearance); kinds.append(s.kind)
			coconut += float(s.coconut)
			if float(s.tn) > 0.0 or float(s.forest) > 0.0 or float(s.teak) > 0.0 or float(s.dry) > 0.0: any = true
	if not any: return {}
	return {tn = tn, forest = forest, teak = teak, dry = dry, clearance = clearance, kinds = kinds, coconut = coconut / float(N * N), step = step, origin = origin}

## The blended weights at a tile-local point: {tn, forest, teak, dry, clearance, kind}.
static func at(f: Dictionary, x: float, z: float) -> Dictionary:
	var u := clampf(x / float(f.step), 0.0, N - 1.001); var v := clampf(z / float(f.step), 0.0, N - 1.001)
	var i := floori(u); var j := floori(v); u -= i; v -= j
	var k := j * N + i
	var out := {}
	for name: String in ["tn", "forest", "teak", "dry", "clearance"]:
		var a: PackedFloat32Array = f[name]
		out[name] = lerpf(lerpf(a[k], a[k + 1], u), lerpf(a[k + N], a[k + N + 1], u), v)
	var kinds: Array = f.kinds
	out.kind = kinds[(j + roundi(v)) * N + i + roundi(u)]
	if out.kind == "":
		for c in [k, k + 1, k + N, k + N + 1]:
			if kinds[c] != "": out.kind = kinds[c]; break
	if float(out.tn) > .3 and out.kind == "" and float(out.teak) <= 0.0 and not Regions.GAP_OFF:
		# The dry country's irrigated coconut farms (the Pollachi side's groves): blocks
		# of some hectares on a bore well, palms in rows (absolute metres: tiles agree).
		var o: Vector3 = f.origin
		var ax := o.x + x; var az := o.z + z
		var n := sin(ax * .0063 + sin(az * .0037) * 1.7 + 2.1) * sin(az * .0058 + sin(ax * .0044) * 1.5 + .7)
		# Farms, not town: none in Coimbatore and Podanur (tamil_towns.gd urban).
		# On all of the Coimbatore and Pollachi side; few or none on the Tirunelveli plain.
		var from := lerpf(1.0, .5, float(f.coconut))
		var block := smoothstep(from, from + .12, n) * smoothstep(.3, .6, float(out.tn)) * (1.0 - preload("res://game/tamil_towns.gd").urban(Vector2(ax, az)))
		if block > 0.0:
			out.forest = maxf(float(out.forest), block * .9)
			out.kind = "coconut_plantation"
	if float(out.teak) > 0.0 and out.kind == "":
		# Nilambur: teak plantations and rubber estates in blocks of some hectares, a
		# planted block where the noise is high (absolute metres: tiles agree).
		var o: Vector3 = f.origin
		var ax := o.x + x; var az := o.z + z
		var n := sin(ax * .0071 + sin(az * .0043) * 1.9) * sin(az * .0066 + sin(ax * .0051) * 1.3)
		var block := smoothstep(.12, .3, n) * float(out.teak)
		if block > 0.0:
			out.forest = maxf(float(out.forest), block * .95)
			out.kind = "rubber_plantation" if sin(ax * .0019 - az * .0023) > .35 else "teak_plantation"
	return out

## The forest's own kind where a mapped wood (land class 3) or a hillside stands
## beyond the reserve's belt: Tamil Nadu's dry scrub, else Kerala's deciduous.
static func wood_kind(w: Dictionary) -> String:
	if w.kind != "": return w.kind
	return "tn_dry_scrub" if float(w.tn) > .5 else "kerala_deciduous"

## How much of a forest stands at a point: the reserve belt, mapped woods and
## hillsides above the line in the dry country.
static func forest_weight(w: Dictionary, land: int, above_rail: float) -> float:
	var forest := float(w.forest)
	var regional := maxf(float(w.dry), float(w.tn))
	if regional > 0.0:
		if land == 3: forest = maxf(forest, .85 * minf(1.0, regional * 2.0))
		forest = maxf(forest, smoothstep(14.0, 40.0, above_rail) * .9 * minf(1.0, regional * 1.6))
	return forest

## A coast pick ({kind, scale}) turned into what grows here, or {} for nothing.
## `role`: "near" (models beside the line), "grove", "canopy" (billboards),
## "far" (the far patches), "hedge", "under".
static func swap(f: Dictionary, r: RandomNumberGenerator, p: Vector3, pick: Dictionary, role: String, rail_distance: float, land: int = 0, above_rail: float = 0.0) -> Dictionary:
	var w := at(f, p.x, p.z)
	var forest := forest_weight(w, land, above_rail)
	# Paddy stays open: no plantation on the field bunds.
	if land == 2 and str(w.kind).ends_with("plantation"): forest = 0.0
	# Coconut farms are billboards only (the canopy, forest_fill beyond IMPOSTOR_RAIL):
	# rows of full-mesh palms beside the line cost too much.
	if w.kind == "coconut_plantation" and not role in ["canopy", "far"]: forest = 0.0
	if forest > 0.0 and r.randf() < forest:
		# The lineside clearance (ghat.json clearance_m): no tree, nor its crown, in it.
		if rail_distance < float(w.clearance) + 3.0 and float(w.clearance) > 0.0: return {} if role != "under" else _forest_under(r, w, rail_distance)
		if role == "under": return _forest_under(r, w, rail_distance)
		if role == "hedge": return {} if r.randf() < .5 else {kind = "shrub", scale = Vector3(r.randf_range(1.6, 2.6), r.randf_range(1.0, 1.6), r.randf_range(1.6, 2.6))}
		return forest_tree(r, wood_kind(w), role)
	if float(w.teak) > 0.0 and r.randf() < float(w.teak) * .55:
		if role == "under" or role == "hedge": return pick
		return _teak_country(r, role, pick)
	if float(w.dry) > 0.0 or float(w.tn) > 0.0:
		var o: Vector3 = f.origin
		return _dry(r, w, pick, role, Vector2(p.x + o.x, p.z + o.z))
	return pick

static func forest_tree(r: RandomNumberGenerator, kind: String, role: String) -> Dictionary:
	var roll := r.randf()
	var far := role in ["canopy", "far"]
	match kind:
		"teak_plantation":
			if roll < .9: return _teak(r)
			return _bamboo(r)
		"coconut_plantation":
			# Farm palms: one planting, so one height, shorter than Kerala's garden giants.
			var w := r.randf_range(.92, 1.05)
			return {kind = "coconut_palm", scale = Vector3(w, r.randf_range(.82, 1.0), w)}
		"rubber_plantation":
			# Rubber: slender, straight, a light high crown (the teak model, narrower; the
			# scanned broadleaf would cost 30 M triangles in rows).
			return {kind = TEAK, scale = Vector3(r.randf_range(.6, .75), r.randf_range(.8, .95), r.randf_range(.6, .75))}
		"tn_dry_scrub":
			if roll < .08: return {}
			if roll < .58: return _thorn(r, 1.0)
			if roll < .84: return _neem(r, 1.0)
			if roll < .94: return _teak(r, .8)
			return _bamboo(r, .8)
		_:
			# Moist deciduous: teak, Terminalia / venteak (the neem model, taller), bamboo;
			# the far canopy adds the broad scanned crowns.
			if roll < .40: return _teak(r)
			if roll < .66: return _neem(r, 1.25)
			if roll < .84 or not far: return _bamboo(r)
			return {kind = "rain_tree", scale = Vector3.ONE * r.randf_range(.9, 1.2)}

static func _forest_under(r: RandomNumberGenerator, w: Dictionary, rail_distance: float) -> Dictionary:
	# Lantana 1-3 m beyond the clearance; inside it only low growth.
	if float(w.clearance) > 0.0 and rail_distance < float(w.clearance):
		return {} if r.randf() < .7 else {kind = "shrub", scale = Vector3(r.randf_range(.8, 1.2), r.randf_range(.35, .6), r.randf_range(.8, 1.2))}
	if wood_kind(w) == "tn_dry_scrub" and r.randf() < .35: return _thorn(r, .55)
	return {kind = "shrub", scale = Vector3(r.randf_range(1.5, 2.6), r.randf_range(1.0, 1.9), r.randf_range(1.5, 2.6))}

static func _teak_country(r: RandomNumberGenerator, role: String, pick: Dictionary) -> Dictionary:
	var roll := r.randf()
	if roll < .62: return _teak(r)
	if roll < .78: return _bamboo(r)
	# A rubber tree (see forest_tree).
	if roll < .92: return {kind = TEAK, scale = Vector3(r.randf_range(.6, .75), r.randf_range(.8, .95), r.randf_range(.6, .75))}
	return pick

static func _dry(r: RandomNumberGenerator, w: Dictionary, pick: Dictionary, role: String, at: Vector2) -> Dictionary:
	var tn := float(w.tn); var dry := float(w.dry)
	var kind: String = pick.get("kind", "")
	# The dry country is more open: fewer trees altogether, fewest in the far canopy,
	# and not evenly thinned (that reads as savanna): open fields where the noise
	# says so, tree clumps round the wells and villages between.
	var far := role in ["canopy", "far"]
	var cut := (.65 if far else .45) if Regions.GAP_OFF else (lerpf(.25, .95, open_fields(at)) if far else lerpf(.15, .8, open_fields(at)))
	if r.randf() < cut * tn: return {}
	if role == "hedge":
		# Field and compound boundaries: Prosopis and thorny hedges, not hibiscus.
		if r.randf() < .3 * dry + .6 * tn: return _thorn(r, r.randf_range(.5, .8))
		return pick
	if role == "under":
		if kind in ["tf3_KL_LS_Colocasia_Clump", "tf3_KL_LS_Fern_Clump", "reeds", "tf3_KL_LS_Pandanus_Clump"] and r.randf() < .4 * dry + .5 * tn:
			return {} if r.randf() < .5 else _thorn(r, r.randf_range(.35, .6))
		return pick
	if kind in PALMS:
		if r.randf() < clampf(.75 * dry + .2 * tn, 0.0, .95):
			var roll := r.randf()
			if roll < lerpf(.85, .55, tn): return _palmyra(r)
			if roll < lerpf(.95, .8, tn): return _neem(r)
			return _thorn(r, 1.0)
		return pick
	if kind == "banana_clump" or kind == "tf3_KL_LS_Banana_Clump":
		# Bananas only in irrigated plots in the dry country.
		if r.randf() < .3 * dry + .65 * tn: return {} if r.randf() < .6 else _thorn(r, .8)
		return pick
	if kind in BROADLEAF or kind.contains("Jackfruit"):
		if r.randf() < .5 * dry + .3 * tn: return _neem(r)
		return pick
	if kind == "shrub" and r.randf() < .6 * tn: return _thorn(r, r.randf_range(.5, .8))
	return pick

## 0 where the dry country's trees gather (wells, villages, temple groves) .. 1 open
## fields, on a few-hundred-metre noise in absolute metres (tiles agree).
static func open_fields(at: Vector2) -> float:
	var n := sin(at.x * .0049 + sin(at.y * .0031) * 1.6) * sin(at.y * .0044 + sin(at.x * .0027) * 1.2) 		+ .35 * sin(at.x * .0131 - at.y * .0107 + 1.3)
	return smoothstep(-.45, .55, n)

static func _palmyra(r: RandomNumberGenerator) -> Dictionary:
	var w := r.randf_range(.85, 1.1)
	return {kind = PALMYRA, scale = Vector3(w, r.randf_range(.75, 1.15), w)}
static func _neem(r: RandomNumberGenerator, size: float = 1.0) -> Dictionary:
	var s := r.randf_range(.8, 1.25) * size
	return {kind = NEEM, scale = Vector3(s, s * r.randf_range(.85, 1.1), s)}
static func _thorn(r: RandomNumberGenerator, size: float) -> Dictionary:
	var s := r.randf_range(.75, 1.25) * size
	return {kind = THORN, scale = Vector3(s, s * r.randf_range(.8, 1.15), s)}
static func _teak(r: RandomNumberGenerator, size: float = 1.0) -> Dictionary:
	var s := r.randf_range(.85, 1.2) * size
	return {kind = TEAK, scale = Vector3(s, s * r.randf_range(.9, 1.2), s)}
static func _bamboo(r: RandomNumberGenerator, size: float = 1.0) -> Dictionary:
	var s := r.randf_range(.75, 1.1) * size
	return {kind = BAMBOO, scale = Vector3(s, s * r.randf_range(.85, 1.1), s)}

## Extra forest for the ghat and the dry country's woods and hillsides: a closed
## stand from the clearance's edge outwards (models within 70 m, billboards
## beyond), with plantation teak in rows. Only where the field says forest.
const FOREST_ATTEMPTS := 3400
const FOREST_MODELS := 320 # model trees a tile at most (the rest are billboards)
static func forest_fill(chunk, f: Dictionary) -> void:
	var r: RandomNumberGenerator = chunk.rng
	var taken := {}
	var models := 0
	var StationSites := preload("res://game/coastal_station_sites.gd")
	for i in FOREST_ATTEMPTS:
		var p := Vector3(r.randf_range(0, 512), 0, r.randf_range(0, 512))
		var w := at(f, p.x, p.z)
		var land: int = chunk._class_at(p.x, p.z)
		if land in [2, 4, 5, 6, 7, 8]: continue
		var absolute := Vector2(p.x + chunk.origin.x, p.z + chunk.origin.z)
		var rail: Dictionary = chunk.geo.nearest_rail(absolute.x, absolute.y)
		var above: float = chunk.geo.height_at(absolute.x, absolute.y) - float(rail.height)
		var forest := forest_weight(w, land, above)
		if forest <= 0.0 or r.randf() > forest: continue
		var kind := wood_kind(w)
		var cover: float = {"kerala_deciduous": .75, "tn_dry_scrub": .45, "teak_plantation": .85, "rubber_plantation": .85, "coconut_plantation": .9}.get(kind, .6)
		if r.randf() > cover: continue
		if kind in ["teak_plantation", "rubber_plantation", "coconut_plantation"]:
			# Planted rows on an absolute grid: teak about 4.5 m, rubber 6 by 3.5 m, coconut 7.5 m.
			var grid: Vector2 = {"teak_plantation": Vector2(4.5, 4.5), "rubber_plantation": Vector2(6.0, 3.5)}.get(kind, Vector2(7.5, 7.5))
			p.x = clampf(roundf(absolute.x / grid.x) * grid.x - chunk.origin.x, 0, 511.9)
			p.z = clampf(roundf(absolute.y / grid.y) * grid.y - chunk.origin.z, 0, 511.9)
			absolute = Vector2(p.x + chunk.origin.x, p.z + chunk.origin.z)
		var clearance: float = maxf(float(w.clearance), 10.0)
		if float(rail.distance) < clearance + 3.0: continue
		var cell := Vector2i(floori(p.x / 4.0), floori(p.z / 4.0))
		if taken.has(cell): continue
		if StationSites.contains(chunk.geo.station_sites, absolute.x, absolute.y, 12): continue
		if chunk._near_mapped_rail(Vector2(p.x, p.z), clearance): continue
		if not chunk.occupancy.clear(Vector2(p.x, p.z), 2.5): continue
		var pick := forest_tree(r, kind, "near" if float(rail.distance) < chunk.IMPOSTOR_RAIL else "canopy")
		if pick.is_empty(): continue
		p.y = chunk._ground(p.x, p.z)
		if not is_finite(p.y) or chunk.wet_samples.get(Vector2(p.x, p.z), false): continue
		# Coconut farms only as billboards: full-mesh palms in rows cost too much.
		if kind == "coconut_plantation" and float(rail.distance) < chunk.IMPOSTOR_RAIL: continue
		if float(rail.distance) < chunk.IMPOSTOR_RAIL and models < FOREST_MODELS:
			p.y = preload("res://game/geographic_planting_site.gd").height(chunk, Vector2(p.x, p.z), .6)
			if not is_finite(p.y): continue
			chunk.library.place(pick.kind, p, r.randf() * TAU, pick.scale)
			models += 1
		elif float(rail.distance) >= chunk.IMPOSTOR_RAIL:
			chunk.library.place_far(pick.kind, p, r.randf() * TAU, pick.scale)
		else: continue
		taken[cell] = true
		chunk.occupancy.add_road(Vector2(p.x, p.z), Vector2(p.x, p.z), .8)

## Avenue trees: tamarind and neem lining the dry country's roads (old district
## roads and highways in Palakkad and round Coimbatore are planted with them), in
## stretches some hundreds of metres long, a tree every 12-18 m each side just off
## the carriageway. Models within IMPOSTOR_RAIL of the railway (at most
## AVENUE_MODELS a tile), billboards beyond; no tall crown within 22 m of a track.
const AVENUE_ROADS := {"trunk": 7.0, "primary": 6.0, "secondary": 5.2, "tertiary": 4.6, "unclassified": 3.9}
const AVENUE_MODELS := 48
static func avenues(chunk, f: Dictionary) -> int:
	var StationSites := preload("res://game/coastal_station_sites.gd")
	var Site := preload("res://game/geographic_planting_site.gd")
	var origin := Vector2(chunk.origin.x, chunk.origin.z)
	var placed := 0
	var models := 0
	if Regions.GAP_OFF: return 0
	for feature: Dictionary in chunk.tile_features:
		if feature.kind != "road": continue
		var tags: Dictionary = feature.tags
		var offset: float = AVENUE_ROADS.get(tags.get("highway", ""), -1.0)
		if offset < 0.0 or tags.get("bridge", "no") != "no" or tags.get("tunnel", "no") != "no": continue
		for line in chunk._lines(feature.geometry):
			for i in range(1, line.size()):
				var a := Vector2(line[i - 1][0], line[i - 1][1]); var b := Vector2(line[i][0], line[i][1])
				var length := a.distance_to(b)
				if length < 6.0: continue
				var along := (b - a) / length
				var normal := Vector2(-along.y, along.x)
				# Trees on an absolute 15 m lattice along the segment: tiles agree.
				var first := ceilf((a + origin).dot(along) / 15.0) * 15.0
				var t := first - (a + origin).dot(along)
				while t < length:
					var at := a + along * t
					t += 15.0
					if at.x < 3 or at.y < 3 or at.x > 509 or at.y > 509: continue
					var w := at(f, at.x, at.y)
					var weight := maxf(float(w.tn), float(w.dry) * .7) * (1.0 - float(w.forest))
					var absolute := at + origin
					# Lined stretches and bare ones along the same road.
					var lined := sin(absolute.x * .0037 + absolute.y * .0029 + sin(absolute.y * .0011) * 2.0)
					if lined < .55 - weight * .9: continue
					for side in [-1.0, 1.0]:
						var h := _hash(absolute, side)
						if h < .2: continue # a gap in the row
						var p: Vector2 = at + normal * side * (offset + h * 1.6) + along * (h - .5) * 4.0
						if p.x < 3 or p.y < 3 or p.x > 509 or p.y > 509: continue
						if chunk._class_at(p.x, p.y) in [4, 5, 8]: continue
						var abs_p := p + origin
						var rail: Dictionary = chunk.geo.nearest_rail(abs_p.x, abs_p.y)
						if float(rail.distance) < 24.0 or chunk._near_mapped_rail(p, 12): continue
						if StationSites.contains(chunk.geo.station_sites, abs_p.x, abs_p.y, 12): continue
						if chunk.geo.vegetation_clearance != null and not chunk.geo.vegetation_clearance.clear(abs_p, 4.5): continue
						if not chunk.occupancy.clear(p, 2.4): continue
						var model: bool = float(rail.distance) < float(chunk.IMPOSTOR_RAIL)
						if model and models >= AVENUE_MODELS: continue
						var y: float = Site.height(chunk, p, .6)
						if not is_finite(y): continue
						# Tamarind: a great dome of fine dark leaves (the neem model, larger).
						var s := lerpf(1.35, 1.8, h) if h > .55 else lerpf(.95, 1.2, h / .55)
						var scale := Vector3(s, s * lerpf(.9, 1.05, fmod(h * 7.0, 1.0)), s)
						if model:
							chunk.library.place(NEEM, Vector3(p.x, y, p.y), h * TAU * 5.0, scale); models += 1
						else:
							chunk.library.place_far(NEEM, Vector3(p.x, y, p.y), h * TAU * 5.0, scale)
						chunk.occupancy.add_road(p, p, 2.0)
						placed += 1
	return placed

static func _hash(p: Vector2, salt: float) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x * 2.0), roundi(p.y * 2.0), roundi(salt * 7.0 + 11.0))), 100000)) / 100000.0

## Tamil Nadu's fields (land class 2) are drawn as dry fields, not paddy.
static func dry_fields(f: Dictionary, x: float, z: float) -> bool:
	return float(at(f, x, z).tn) > .5

## The ground of a regional tile: drier tints (returned in `tints`) and the region
## channel per vertex for geographic_ground_regional.gdshader (`regions`: r dry
## grass, g black-cotton soil share, b forest floor, a fallow). `vertices` are the
## tile's lattice in tile-local metres, row by row.
static func ground(chunk, f: Dictionary, vertices: PackedVector3Array, colours: PackedColorArray) -> Dictionary:
	var count := vertices.size()
	var side := roundi(sqrt(float(count)))
	var size: float = vertices[count - 1].x
	# Rail distance on a coarse lattice (at most 17 x 17), for the forest floor's edge.
	var coarse := mini(side, 17)
	var rail := PackedFloat32Array(); rail.resize(coarse * coarse)
	var needs_rail := false
	for v: float in f.forest: if v > 0.0: needs_rail = true
	if needs_rail:
		for j in coarse:
			for i in coarse:
				var x := size * i / float(coarse - 1); var z := size * j / float(coarse - 1)
				rail[j * coarse + i] = float(chunk.geo.nearest_rail(chunk.origin.x + x, chunk.origin.z + z).distance)
	var regions := PackedColorArray(); regions.resize(count)
	var tints := colours.duplicate()
	const DRY_TINT := Color(.42, .42, .25)
	for k in count:
		var p := vertices[k]
		var w := at(f, p.x, p.z)
		var land: int = chunk._class_at(minf(p.x, 511.0), minf(p.z, 511.0))
		var tn := float(w.tn)
		# The Palakkad plain is only a little drier than the coast; Tamil Nadu much more.
		var dry := clampf(float(w.dry) * .5 + tn * .45, 0.0, 1.0)
		var ax: float = p.x + chunk.origin.x; var az: float = p.z + chunk.origin.z
		# Black-cotton soil in broad patches over the Tamil Nadu plain, red soil between.
		var n := sin(ax * .0041 + sin(az * .0029) * 1.7) * sin(az * .0036 + sin(ax * .0023) * 1.4)
		var black := smoothstep(.05, .45, n) * tn
		var forest := float(w.forest)
		if land == 3 and maxf(float(w.dry), tn) > 0.0: forest = maxf(forest, .8)
		if forest > 0.0 and needs_rail:
			var u := clampf(p.x / size * (coarse - 1), 0.0, coarse - 1.001); var v := clampf(p.z / size * (coarse - 1), 0.0, coarse - 1.001)
			var i := floori(u); var j := floori(v); u -= i; v -= j
			var d := lerpf(lerpf(rail[j * coarse + i], rail[j * coarse + i + 1], u), lerpf(rail[(j + 1) * coarse + i], rail[(j + 1) * coarse + i + 1], u), v)
			forest *= smoothstep(float(w.clearance) + 2.0, float(w.clearance) + 10.0, d)
		var fallow := 0.0
		var tint := tints[k]
		if land == 2 and tn > .5:
			# A patchwork of ploughed and fallow plots and dry crops (millet, maize, pulses).
			var stage: float = preload("res://game/kerala_scenery.gd").parcel(Vector2(ax, az)).stage
			if stage < .55: fallow = .8 * tn
			else: tint = Color(.33, .40, .17, .1)
		elif land in [0, 1, 3]:
			# Open dry country: the garden-shade tint gives way to paler open ground.
			var t := DRY_TINT; t.a = tint.a
			tint = tint.lerp(t, clampf(dry * .7 + tn * .2, 0.0, 1.0) * (1.0 - forest * .6))
		tints[k] = tint
		regions[k] = Color(dry * (1.0 - forest * .5), black, forest, fallow)
	return {regions = regions, tints = tints}
