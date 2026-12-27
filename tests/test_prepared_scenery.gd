extends RefCounted
## The prepared scenery (game/prepared_scenery.gd) is what the game works out itself, and
## what is read back answers the scenery's questions the same.
const Railway := preload("res://sim/prepared_railway.gd")
const Scenery := preload("res://game/prepared_scenery.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Starts := preload("res://persistence/service_starts.gd")

func test_prepared_scenery_is_what_the_game_works_out() -> Variant:
	Kerala.todays_railway(false)
	if not FileAccess.file_exists(Scenery.FILE): return true # none made here: the game works it out
	var kept := Railway.read(Scenery.FILE, Scenery.key(true))
	if kept.is_empty(): return true # made from other sources than these: the game does not take it either
	var start: Dictionary = Starts.load_start(Starts.catalogue().data.services[200])
	if not start.ok: return start.reason
	var w: RailWorld = start.world
	if kept.places.day != Scenery.day(w): return "the day it was made with"
	var parts := Scenery.make(w)
	for name: String in parts:
		if var_to_bytes(parts[name]) == var_to_bytes(kept[name]): continue
		for inner in parts[name]:
			if var_to_bytes(parts[name][inner]) != var_to_bytes(kept[name][inner]): return "%s / %s differs" % [name, inner]
	var geo = Scenery.geo_of(w, kept); var clearance = Scenery.clearance_of(kept)
	var made = preload("res://game/geographic_data.gd").new(w.scenery.route)
	made.install_railway(w); made.station_sites = parts.places.sites
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for i in 4000:
		var seg: Dictionary = geo.segments[rng.randi() % geo.segments.size()]
		var p := Vector2(seg.a.x + rng.randf_range(-90, 90), seg.a.z + rng.randf_range(-90, 90))
		if geo.ground_at(p.x, p.y) != made.ground_at(p.x, p.y): return "ground at %s" % p
		if geo.formation_support.nearest(p) != made.formation_support.nearest(p): return "nearest road at %s" % p
	return true if clearance._native.size() > 100000 else "clearance holds only %d" % clearance._native.size()
