extends RefCounted
## Short drives on which something goes wrong (docs/disruptions/drives.md "With a failure on the way").
##
## Which kinds there are is read from the disruptions' own list (disruptions/registry.gd): nothing here knows
## one by name. A drive of the day is offered again with a kind of trouble; where it happens is found when
## the drive starts, on the railway as it is then, by the kind's own pick(), and it is placed and timed so that
## the player meets it. The build drives each one (tools/prove_drives.gd) and keeps those in
## which it was met, ended, and cost no more than MOST_COST: whether a kind is fit for a short drive is
## measured, not declared. A day nobody has driven offers only kinds that were proved on the shipped one.
const Registry := preload("res://disruptions/registry.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Places := preload("res://disruptions/places.gd")

const KIND := "trouble"             # the drive's kind, beside the finder's
const NAME := "When things go wrong"
const MOST := 20                    # drives of this sort in a list
const MOST_COST := 900.0            # seconds the trouble may cost the train
const LONGEST := 2300.0             # of the drive itself, so that with the trouble it stays under an hour
## The part of the way on which it is met: something to do before it, and time to run after it.
const FROM := .12
const TO := .7
const BEFORE := 240.0               # it begins this long before the train should get there,
const AFTER := 300.0                # and lasts at least this long after
const TRIES := 24

## The drives of `drives` with a trouble each: `per_kind` of each of `kinds` (ids; in the registry's order),
## spread over trains, hours and places. Not one that promises another train or ends at the edge of the map: a
## failure would make the words of the first untrue, and the second ends without a stand.
static func offer(drives: Array, kinds: Array, per_kind: int) -> Array:
	var fit := drives.filter(func(d): return d.promise.is_empty() and not d.get("edge", false) and int(d.stops) >= 2 and d.arrives - d.clock <= LONGEST)
	var made := []
	var used := {}
	for turn in per_kind:
		for id: String in kinds:
			var kind = Registry.kind(id)
			if kind == null: continue
			var best := {}; var least := INF
			for d: Dictionary in fit:
				if made.any(func(m): return m.id == _id(d, id)): continue
				# The same draw for the same day; what has been taken costs more than any draw.
				var cost: float = float(absi(hash([d.id, id])) % 1000) / 1000.0
				for mark in _marks(d): cost += used.get(mark, 0.0)
				if cost < least: least = cost; best = d
			if best.is_empty(): continue
			for mark in _marks(best): used[mark] = used.get(mark, 0.0) + (3.0 if mark.begins_with("train") else 1.0)
			made.append(with(best, kind))
	return made

static func _marks(d: Dictionary) -> Array:
	return ["train " + d.service, "rake " + d.stock, "hour %d" % int(fposmod(d.clock, 86400.0) / 10800.0), "to " + d.to]

static func _id(d: Dictionary, kind_id: String) -> String: return "%s+%s" % [d.id, kind_id]

static func with(d: Dictionary, kind) -> Dictionary:
	var made: Dictionary = d.duplicate(true)
	made.id = _id(d, kind.id())
	made.kind = KIND
	made.erase("proof")
	made.title = "%s on the way to %s" % [kind.title(), d.to]
	made.words = "Somewhere between %s and %s something goes wrong: %s. Drive by what you are told, stop where you must, and wait for control's word. Be at %s by %s, or as soon after it as the railway lets you: what the trouble costs is not yours." % [
		d.from, d.to, kind.title().to_lower(), d.to, preload("res://sim/world_clock.gd").format_time(_by(d)).left(5)]
	made.disruption = {kind = kind.id(), title = kind.title(), seed = absi(hash([made.id, "trouble"])) % 1000000}
	return made

static func _by(d: Dictionary) -> float:
	for goal: Dictionary in d.goals:
		if goal.kind == "arrive": return float(goal.by)
	return float(d.arrives)

## What a drive says of its trouble can be used: {} (none), or a kind this game has.
static func valid(trouble: Dictionary) -> bool:
	return trouble.is_empty() or (trouble.get("kind") is String and trouble.get("title") is String and (trouble.get("seed") is int or trouble.get("seed") is float) and Registry.kind(trouble.kind) != null)

## Puts the trouble of `drive` on its railway, which stands at the moment the player takes over. "" or why not.
static func begin(w: RailWorld, drive: Dictionary) -> String:
	var trouble: Dictionary = drive.disruption
	if trouble.is_empty(): return ""
	var t: Train = w.trains[drive.service]
	var kind = Registry.kind(str(trouble.kind))
	var number := int(trouble.seed)
	Disruptions.choose(w, {mode = "one", seed = number}) # one trouble, this one: nothing else is drawn
	var c = w.disruptions
	var way := Places.way_ahead(w, t, float(drive.km) * 1000.0 * TO)
	for n in TRIES:
		var rng: RandomNumberGenerator = c._rng([number, n])
		var place: Dictionary = kind.pick(w, {rng = rng, train = t.id, control = c, later = true})
		if place.is_empty(): continue
		var share := _met_at(w, t, place, way, float(drive.km) * 1000.0)
		if share < 0.0: continue
		var now := w.clock_seconds()
		var there: float = drive.leaves + share * (drive.arrives - drive.leaves)
		# (warning() is asked of the kind by start().)
		var after := maxf(5.0, there - BEFORE - now)
		var lasts := maxf(kind.minutes(rng), (there + AFTER - now - after) / 60.0)
		var made: Dictionary = c.start(kind.id(), {place = place, after = after, minutes = lasts})
		if made.ok: return ""
	Disruptions.choose(w, {mode = "none"})
	return "This drive needs %s on its way, and there is no place for it now. Choose another drive." % str(trouble.title).to_lower()

## Where on the way, as a share of it, the train meets a trouble at `place`; -1: not at all, too soon or too late.
## A long place that he is on already counts too, if he stays on it. One of the train itself can come at any moment: a third of the way.
static func _met_at(w: RailWorld, t: Train, place: Dictionary, way: Array, metres: float) -> float:
	if place.get("train", "") == t.id: return 1.0 / 3.0
	var edges := {}
	for edge in place.get("edges", []): edges[edge] = true
	if place.has("edge"): edges[place.edge] = true
	if place.has("station"):
		for st: Dictionary in w.stations:
			if st.code == place.station:
				for edge in st.get("platform_tracks", []): edges[edge] = true
	var first := -1.0; var last := -1.0
	for row: Dictionary in way:
		var here: bool = row.signal_id == place.get("signal_id", "-") if not row.signal_id.is_empty() else (edges.has(row.edge) or (place.has("points") and place.points in [w.graph.edges[row.edge].a, w.graph.edges[row.edge].b]))
		if not here: continue
		last = row.distance / metres
		if first < 0.0: first = last
	if first >= FROM: return first
	# Long (a dead length of wire), and he is on it from the beginning: half way along what is left of it.
	return last / 2.0 if last / 2.0 >= FROM else -1.0
