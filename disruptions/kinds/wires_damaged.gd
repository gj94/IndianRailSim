extends "res://disruptions/kind.gd"
## The overhead line between two stations is damaged: something is caught in the wires, or a
## wire is down. One line, or both of a double line, is out of use for electric trains
## until the tower wagon has mended it; diesels go on, but not past a wire that hangs
## down until somebody has looked and made it safe.
##
## How it goes: the whole track between the two stations is dead at first. After some minutes
## the damaged spot is found and cut out; the rest has power again, so that the trains
## inside get away (they roll past the spot with their pantographs lowered). No
## electric train is let in from outside till the end. docs/disruptions/power.md.
const Places := preload("res://disruptions/places.gd")
const Overhead := preload("res://disruptions/overhead.gd")
## Diesels past the men at the spot (assumed).
const PAST_KMH := 30.0
const CAUGHT := ["a large plastic sheet is", "a branch is", "a kite and its string are"]

func id() -> String: return "wires_damaged"
func title() -> String: return "Overhead line damaged"
func weight(_w: RailWorld) -> float: return .6

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var ahead := Overhead.track_ahead(w, ctx, 2000.0, 15000.0).filter(func(row): return not Overhead.is_road(w, row.edge) and not w.depots.has(row.edge) and w.graph.edges[row.edge].length > 300.0)
	if ahead.is_empty(): return {}
	var edge: String = ahead[ctx.rng.randi_range(0, ahead.size() - 1)].edge
	var tracks := [Overhead.track_between(w, edge)]
	var length := 0.0
	for part: String in tracks[0]: length += w.graph.edges[part].length
	if length < 1500.0: return {} # the lead of a station, or a chord
	var down: bool = ctx.rng.randf() < .4
	var other := Overhead.track_beside(w, edge)
	if ctx.rng.randf() < (.6 if down else .3) and not other.is_empty(): tracks.append(other)
	var edges := []
	for track in tracks: edges.append_array(track)
	return {edge = edge, tracks = tracks, edges = edges, down = down, on = "both lines" if tracks.size() > 1 else "the line" if other.is_empty() else "one line", caught = ctx.rng.randi_range(0, CAUGHT.size() - 1), where = Overhead.ends_in_words(w, tracks[0])}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(25.0, 45.0)

func begin(run) -> void:
	var length: float = run.ends_at() - run.now()
	run.stage = "looking for the damage"
	run.data.found = run.now() + minf(length * .3, 240.0 + 240.0 * run.chance())
	run.data.wagon = run.now() + length * (.5 + .1 * run.chance())
	var w: RailWorld = run.world()
	var what: String = "a wire is down" if run.place.down else CAUGHT[int(run.place.caught)] + " caught in the wires"
	Overhead.off(run, run.place.edges, "the overhead line is damaged " + run.place.where, run.place.where)
	if run.place.down:
		for edge: String in run.place.edges: run.block(edge, "a wire is down")
	run.tell(["desk"], "No power %s on %s: %s. %s The tower wagon is called. %s" % [run.place.where, run.place.get("on", "the line"), what,
		"Nothing is sent there until the line has been looked at." if run.place.down else "Diesels may go on.", Overhead.listed(w, run.place.edges)])
	run.tell(["passengers"], "Trains are running late %s: the overhead line is damaged." % run.place.where)

func tick(run) -> void:
	Overhead.tick(run)
	if run.stage == "looking for the damage" and run.now() >= run.data.found:
		var spots := []
		for track: Array in run.place.tracks: spots.append(_spot(run, track))
		run.data.spots = spots
		Overhead.on(run, spots, false)
		if run.place.down: run.lift("shut")
		run.limit_speed(spots, PAST_KMH)
		run.stage = "waiting for the tower wagon"
		var inside: Array = Overhead.trains_on(run.world(), run.place.edges).electric
		run.tell(["desk"], "The damage is found and cut out %s. Diesels pass it at %d km/h.%s No other electric train goes there until it is mended." % [run.place.where, roundi(PAST_KMH), "" if inside.is_empty() else " Electric trains that were on the line (%s) roll past it with their pantographs lowered." % ", ".join(inside)], "", "info")
	elif run.stage == "waiting for the tower wagon" and run.now() >= run.data.wagon:
		run.stage = "being mended"
		run.tell(["desk"], "The tower wagon is at work %s, till about %s." % [run.place.where, preload("res://sim/world_clock.gd").format_time(run.ends_at())], "", "info")
	elif run.stage in ["waiting for the tower wagon", "being mended"] and run.now() >= run.ends_at():
		run.stage = "mended"
		run.lift("edge_speed")
		Overhead.on(run)
		run.tell(["desk"], "The overhead line is mended %s. Electric trains may go there again." % run.place.where, "", "clear")

## Where the damage is: nobody knew till now, so it is where no train stands, or the train
## would have to stay there till it is mended.
static func _spot(run, track: Array) -> String:
	var w: RailWorld = run.world()
	var taken := {}
	for t: Train in w.active_trains():
		for seg: Dictionary in t.path: taken[seg.edge] = true
	var clear := track.filter(func(edge): return not taken.has(edge))
	if clear.is_empty(): return run.place.edge if run.place.edge in track else track[0]
	return clear[mini(int(run.chance() * clear.size()), clear.size() - 1)]

func can_end(run) -> bool: return run.stage == "mended" and Overhead.settled(run)
