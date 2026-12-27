extends "res://disruptions/kind.gd"
## A station road shows occupied although nothing stands on it: a track circuit has failed
## (the current in the rails that tells the cabin where trains are). Trains are taken to the
## other roads. When a train has none, it is let onto this one on a written authority, its
## driver looking out, at 15 km/h (authority.gd): the road itself is sound.
const Places := preload("res://disruptions/places.gd")
const Roads := preload("res://disruptions/roads.gd")
const Platforms := preload("res://disruptions/platforms.gd")
const CAUSES := [["water in the ballast lets the current through", "the water has been drained off"], ["the insulation of a rail joint has worn through", "the joint has new insulation"],
	["the wire at a rail joint has been torn off", "the wire is joined again"], ["the relay in the cabin has failed", "the relay has been changed"]]

const UNSEEN := 2400.0 # when the road is not clear for so long, nobody ever notices and it is over

func id() -> String: return "track_occupied"
func title() -> String: return "Track shows occupied"

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var roads := Places.track_ahead(w, ctx, 1500.0, 15000.0).map(func(a): return a.edge).filter(func(e): return not Places.station(w, e).is_empty())
	var fair := []
	while not roads.is_empty() and fair.size() < 6:
		var road: String = roads.pop_at(ctx.rng.randi_range(0, roads.size() - 1))
		if Roads.every_way_stays(w, {}, [road]): fair.append([.1 + pow(Roads.calls_booked(w, 2400.0, func(stop): return stop.block == road), 2), road])
	return place_at(w, Roads.drawn(fair, ctx.rng)) if not fair.is_empty() else {}

static func place_at(w: RailWorld, road: String) -> Dictionary:
	var st := Places.station(w, road)
	return {edge = road, station = st.code, where = "at " + str(st.name)}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(18.0, 40.0)

func begin(run) -> void:
	run.data.lasts = (run.ends_at() - run.now()) / 60.0
	run.data.cause = int(run.chance() * CAUSES.size())
	_fail(run)

## It is seen when the road is clear and still shows a train: with one on it, or coming onto
## it, nobody notices.
func _fail(run) -> void:
	var w: RailWorld = run.world()
	var road: String = run.place.edge
	if run.lasted() > UNSEEN:
		run.finish()
		return
	if w.occupancy().has(road) or not w.route_holder(road).is_empty(): return
	run.stage = "shows occupied"
	run.data.looked = run.now() + 240.0 + 300.0 * run.chance()
	run.end_in(run.data.lasts)
	run.show_occupied(road, "a track circuit has failed, nobody knows yet why")
	run.tell(["desk"], "%s %s shows occupied, and no train is on it. Trains go to %s instead. One that has no other road may be let onto it on a written authority, at 15 km/h. Somebody is going to look." % [_name(w, road), run.place.where, _others(w, road)])
	run.tell(["passengers"], "Trains %s may use another platform than usual, because of a signalling fault. Listen for the announcements." % run.place.where)

static func _name(w: RailWorld, road: String) -> String:
	var name := Roads.name_of(w, road)
	return name.left(1).to_upper() + name.substr(1)

static func _others(w: RailWorld, road: String) -> String:
	return Roads.names(w, Places.station(w, road).platform_tracks.filter(func(r): return r != road and not Places.station(w, road).get("platform_details", {}).get(r, {}).get("storage", false)))

func tick(run) -> void:
	var w: RailWorld = run.world()
	var road: String = run.place.edge
	if run.stage.is_empty():
		_fail(run)
		return
	if run.stage == "shows occupied" and run.now() >= run.data.looked:
		run.stage = "found"
		var cause: String = CAUSES[run.data.cause][0]
		run.show_occupied(road, "a track circuit has failed, " + cause)
		run.tell(["desk"], "%s %s is clear, its rails are sound: %s. It goes on showing occupied until that is mended." % [_name(w, road), run.place.where, cause], "", "info")
	Platforms.watch(run, run.place.station, func(_t, r, _dir): return r == road, "a track circuit has failed")

func end(run) -> void:
	if run.stage.is_empty(): return
	run.tell(["desk"], "%s %s shows clear again: %s." % [_name(run.world(), run.place.edge), run.place.where, CAUSES[run.data.cause][1]], "", "clear")
	run.tell(["passengers"], "The fault %s has been put right. Trains use their usual platforms again." % run.place.where, "", "clear")
