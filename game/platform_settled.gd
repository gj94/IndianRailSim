extends RefCounted
## People who use the place (docs/station-life.md): on the rows of chairs and the benches, on the floor with their
## backs to the wall and their bags beside them, at a stall's counter, at the tap. Who and where is worked out with
## the things they use (station_life_kit.gd), so the walker's map, the sellers' beats and the crowd that moves know
## them. They are drawn as a crowd of their own (platform_crowd_view.gd, `still`): they keep their places, so a frame
## costs nothing but the distance to the camera. In the small hours most of them are gone; those who wait for a
## morning train lie asleep by the wall (platform_life_plan.gd _sleepers()).
## TRAIN_GAME_NO_SETTLED_PEOPLE=1 leaves them out (for comparisons).
const Figures := preload("res://game/passenger_figures.gd")
const EDGE := 2.02
## Sitting on the floor with crossed legs (assets/models/people/pax_floor_*, tools/blender/build_mpfb_passengers.py).
const ON_FLOOR := ["woman_sari", "man_mundu", "elder_mundu", "man_trousers"]
## A figure's number in the crowd's view: Figures.PEOPLE's own below this, ON_FLOOR's from here on.
const FLOOR_FIRST := 16
## Places on each seat, metres along it from its middle.
const PLACES := {"chairs": [-.84, -.28, .28, .84], "bench_steel": [-.58, 0.0, .58], "bench_orange": [-.56, .02, .58], "bench_granite": [-.58, 0.0, .56]}
const COUNTERS := {"stall_refresh": .95, "stall_books": .8, "fruit_cart": .7, "tea_boiler": .5}
const TAPS := ["water_cooler", "basin"]
## Room for one on the floor.
const SHOULDERS := .84
const BAGS := [Vector3(.42, .58, .24), Vector3(.55, .30, .30)]

static var off := OS.get_environment("TRAIN_GAME_NO_SETTLED_PEOPLE") == "1"

## Main thread, before the station builders: the figures nobody else has loaded.
static func prepare() -> void:
	if off: return
	for person: String in ON_FLOOR:
		if Figures.parts(person, 0, true).size() == 1: Figures.figure("pax_floor_" + person)     # (else one of the new people sits there)

static func figure_name(number: int, seated: bool) -> String:
	return "pax_floor_" + ON_FLOOR[number - FLOOR_FIRST] if number >= FLOOR_FIRST else Figures.kind(Figures.PEOPLE[number], seated)

## Adds to a face's plan `f` (station_life_kit.gd Face): out [{s, lateral, turn: 0 looks to the track, PI away from it,
## how: "seat" | "floor" | "stand", figure, id, bags: [{s, across, size, colour}], rect?}]
static func plan(f, quiet: bool) -> Array:
	var out := []
	if off: return out
	var r := RandomNumberGenerator.new(); r.seed = hash("%s/%s/%d/settled" % [f.station.code, f.face.edge, int(f.side)])
	var heart: float = f.office if f.main else f.middle
	var share: float = {"major": .24, "town": .16, "small": .14, "halt": .12}[f.tier] * (1.0 if f.main else .72)
	if quiet: share = .06
	var number := 0
	var place := func(s: float, lateral: float, turn: float, how: String, figure: int, bags := []) -> Dictionary:
		number += 1
		var one := {s = s, lateral = lateral, turn = turn, how = how, figure = figure, id = absi(hash("%s/%s/%d" % [f.station.code, f.face.edge, r.randi() % 100000])), bags = bags}
		out.append(one); return one
	for item: Dictionary in f.out:
		# (What stands in the furniture's own places has the waiting crowd's people on it already.)
		if PLACES.has(item.kind) and item.has("rect") and absf(item.turn) < .01 and f.under(item.s):
			var near := clampf(1.0 - (absf(float(item.s) - heart) - 30.0) / 90.0, .12, 1.0)
			var full: float = share * near * r.randf_range(.3, 1.7)
			for x: float in PLACES[item.kind]:
				if r.randf() < full: place.call(float(item.s) + x * f.side, float(item.lateral) + .05, r.randf_range(-.12, .12), "seat", r.randi_range(0, Figures.RIDERS - 1)).seat = item.kind
	if quiet: return out
	for item: Dictionary in f.out.duplicate():
		if COUNTERS.has(item.kind):
			var wide: float = COUNTERS[item.kind]
			for k in {"major": 3, "town": 2, "small": 1}.get(f.tier, 0):
				if r.randf() < .62: _stand(f, r, place, item, r.randf_range(-wide, wide))
		elif item.kind in TAPS and r.randf() < {"major": .75, "town": .5, "small": .3, "halt": .15}[f.tier]: _stand(f, r, place, item, r.randf_range(-.2, .2))
	# On the floor, the backs to the wall: thickest by the booking hall.
	var groups: int = {"major": r.randi_range(5, 7) if f.main else r.randi_range(2, 3), "town": r.randi_range(2, 4) if f.main else r.randi_range(0, 2), "small": r.randi_range(0, 2) if f.main else 0, "halt": 1 if f.main and r.randf() < .35 else 0}[f.tier]
	for g in groups:
		var count := 1 + int(r.randf() * r.randf() * 4.4)
		var bags := 1 if r.randf() < .8 else 0
		if count > 2 and r.randf() < .5: bags = 2
		var half := count * SHOULDERS * .5
		var kind := "_floor%d_%d" % [count, bags]
		f.sizes[kind] = [[-half - .04, -.58, half + .04 + bags * .62, .20]]
		var at: float = heart + (1.0 if r.randf() < .5 else -1.0) * r.randf_range(5.0, 24.0 + g * 9.0)
		if not f.put(kind, at, 18.0, 0, .10, 0.0, 1): continue
		var spot: Dictionary = f.out.pop_back()
		var family := count > 1
		for k in count:
			var figure: int = [0, 1, 0, 3, 2, 0][r.randi_range(0, 5)] if not (family and k == 0) else 0
			var luggage := []
			if k == 0:
				for b in bags:
					var size: Vector3 = BAGS[r.randi_range(0, 1)]
					luggage.append({s = float(spot.s) + (half + .34 + b * .62) * f.side, across = float(spot.lateral) - .02 - EDGE - f.width * .5, size = size, colour = preload("res://game/platform_crowd_plan.gd").BAG_COLOURS[r.randi_range(0, 4)]})
			var one: Dictionary = place.call(float(spot.s) + (-half + SHOULDERS * (k + .5)) * f.side + r.randf_range(-.03, .03), float(spot.lateral) + r.randf_range(-.04, .0), r.randf_range(-.35, .35), "floor", FLOOR_FIRST + figure, luggage)
			if k == 0: one.rect = spot.rect
	return out

## One standing before a thing, turned to it.
static func _stand(f, r: RandomNumberGenerator, place: Callable, item: Dictionary, along: float) -> void:
	var q: Rect2 = item.rect if item.has("rect") else f.rect(item.kind, item.s, item.lateral, item.turn)
	var s: float = q.get_center().x + along; var lateral: float = q.position.y - .36
	var own := Rect2(s - .2, lateral - .2, .4, .4)
	if not f.room(own, .06) or not f.under(s): return
	f.taken.append(own)
	place.call(s, lateral, PI + r.randf_range(-.3, .3), "stand", [0, 1, 3, 4, 5][r.randi_range(0, 4)]).rect = own

## A station's settled people as a crowd of their own that never moves, and their bags to `luggage`
## (geographic_railway_chunk.gd, on a builder's thread).
static func seat(root: Node3D, w, station: Dictionary, origin: Vector3, luggage: Array) -> void:
	const Kit := preload("res://game/station_life_kit.gd")
	if off or not Kit.on(): return
	const Bands := preload("res://game/station_platform_bands.gd")
	var graph = w.graph
	var crowd = preload("res://game/platform_crowd_view.gd").new()
	crowd.name = "SettledCrowd"; crowd.still = true
	for face: Dictionary in Bands.faces(station):
		if not Bands.usable(face): continue
		# (Planned with the things already, as a rule: then no map of the platform is needed.)
		var nav = null
		if not Kit.known(w, station, face):
			nav = preload("res://game/platform_navigation.gd").new(w, face.edge, int(face.platform_side))
			if nav.edge.is_empty(): continue
		for one: Dictionary in Kit.people(w, station, face, nav):
			var out: Vector3 = graph.tangent(face.edge, one.s, 1).cross(Vector3.UP) * float(face.platform_side)
			var at: Vector3 = graph.position_relative(face.edge, one.s, origin) + out * float(one.lateral) + Vector3.UP * 1.27
			var look := Vector3(-out.x, 0, -out.z).normalized().rotated(Vector3.UP, float(one.turn))
			crowd.add(Transform3D(Basis.looking_at(look), at), one.id, one.how != "stand", false, {}, int(one.figure))
			if one.has("seat"): crowd.benches[crowd.people.size() - 1] = one.seat
			crowd.day.append(0 if one.bags.is_empty() and posmod(int(one.id) / 11, 10) < {"seat": 3, "floor": 1, "stand": 2}[one.how] else 1)
			for bag: Dictionary in one.bags:
				var lateral: float = EDGE + float(face.platform_width) * .5 + float(bag.across)
				var along: Vector3 = graph.tangent(face.edge, bag.s, 1); along = Vector3(along.x, 0, along.z).normalized()
				var foot: Vector3 = graph.position_relative(face.edge, bag.s, origin) + along.cross(Vector3.UP) * float(face.platform_side) * lateral + Vector3.UP * 1.27
				luggage.append([Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), foot), bag, false])
	if crowd.people.is_empty(): crowd.free()
	else: root.add_child(crowd)
