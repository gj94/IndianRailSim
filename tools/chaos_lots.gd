extends SceneTree
## Run A of docs/chaos-mode-plan.md: the plans of chaos mode drawn for every service of the shipped day, nothing run.
##   <godot> --headless --path . --script res://tools/chaos_lots.gd -- [--seeds=20] [--levels=light,steady,full] [--services=K1,V001] [--weather=heavy] [--print]
## Counts how many are drawn against the rate of the level, the time between them, the kinds, and looks for places where they must
## not be. Exits 1 when a rule is broken.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Chaos := preload("res://disruptions/chaos.gd")
const Registry := preload("res://disruptions/registry.gd")
const Places := preload("res://disruptions/places.gd")
const Fracture := preload("res://disruptions/kinds/rail_fracture.gd")

func _initialize() -> void: call_deferred("run")

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var w := Trial.day("00:00")
	var seeds := int(_arg("seeds", "20"))
	var only := Array(_arg("services").split(",", false))
	var weather := {} if _arg("weather").is_empty() else {level = _arg("weather")}
	var talk := "--print" in OS.get_cmdline_user_args()
	if not _arg("places").is_empty(): places(w, _arg("places")); quit(); return
	var wrong := []; var worst := [0.0, ""]; var drawn := 0
	for level: String in _arg("levels", "light,steady,full").split(","):
		var sums := {services = 0, wanted = 0.0, planned = 0, placed = 0, least = 0, moved = 0}
		var kinds := {}; var gaps := []; var none := {}; var ms := 0.0
		for t: Train in w.trains.values():
			var tt = t.timetable
			if tt == null or t.lifecycle != "scheduled" or (not only.is_empty() and t.id not in only): continue
			var first: float = tt.planned_departure(0); var last: float = tt.planned_arrival(tt.stops.size() - 1)
			var minutes := (last - first) / 60.0
			for seed_value in seeds:
				var before := Time.get_ticks_usec()
				var made := Disruptions.choose(w, {mode = "chaos", level = level, seed = seed_value, service = t.id, weather = weather})
				var took := (Time.get_ticks_usec() - before) / 1000.0
				ms += took; drawn += 1
				if took > worst[0]: worst = [took, t.id]
				if not made.ok: wrong.append("%s: %s" % [t.id, made.reason]); continue
				var chaos = w.disruptions.chaos
				sums.services += 1
				sums.wanted += minutes / 60.0 / Chaos.LEVELS[level].hours
				sums.planned += chaos.planned
				if level == "full" and chaos.planned < 1: wrong.append("%s has none on full" % t.id)
				var begins := -INF; var kind := ""
				for event: Dictionary in chaos.events:
					if event.state == "dropped": none[t.id] = none.get(t.id, 0) + 1; continue
					sums.placed += 1
					kinds[event.kind] = kinds.get(event.kind, 0) + 1
					var starts: float = event.booked - event.lead
					if is_finite(begins): gaps.append((starts - begins) / 60.0)
					if starts < begins + Chaos.APART[level] * 60.0 - 1.0: wrong.append("%s seed %d: %.0f min apart" % [t.id, seed_value, (starts - begins) / 60.0])
					if minutes >= Chaos.SHORT and (starts < first + Chaos.FIRST * 60.0 - 1.0 or starts > last - Chaos.LAST * 60.0 + 1.0): wrong.append("%s seed %d: begins %.0f min after the start, %.0f before the end" % [t.id, seed_value, (starts - first) / 60.0, (last - starts) / 60.0])
					if event.kind == kind: sums.least += 1 # the same twice running
					begins = starts; kind = event.kind
					for row: Dictionary in [event] + event.others:
						var no := forbidden(w, event.kind, row.place, minutes)
						if not no.is_empty(): wrong.append("%s seed %d %s %s: %s" % [t.id, seed_value, event.kind, row.place.edge, no])
					if talk: print("%s %s seed %d: %s %s at %s, %.0f min before it, lasts %.0f, %d others" % [level, t.id, seed_value, event.kind, event.place.where, preload("res://sim/world_clock.gd").format_time(event.booked), event.lead / 60.0, event.place.minutes, event.others.size()])
				Disruptions.choose(w, {mode = "none"})
		gaps.sort()
		print("LOTS %s: %d journeys, wanted %.1f, drawn %d (%+.1f %%), with a place %d (%+.1f %%); the same kind twice running %d; %.1f ms each; gap least %.0f min, median %.0f; kinds %s" % [level, sums.services, sums.wanted, sums.planned, (sums.planned / maxf(1.0, sums.wanted) - 1.0) * 100.0,
			sums.placed, (sums.placed / maxf(1.0, sums.wanted) - 1.0) * 100.0, sums.least, ms / maxf(1.0, sums.services), gaps[0] if not gaps.is_empty() else -1.0, gaps[gaps.size() / 2] if not gaps.is_empty() else -1.0, kinds])
		if not none.is_empty(): print("  without a place: %s" % none)
	print("LOTS slowest %.0f ms (%s); %d rules broken%s" % [worst[0], worst[1], wrong.size(), "" if wrong.is_empty() else ":\n  " + "\n  ".join(wrong.slice(0, 20))])
	quit(1 if not wrong.is_empty() else 0)

## --places=<kind>: on how many places of each service's way it could be, and which services have none.
func places(w: RailWorld, id: String) -> void:
	var kind = Registry.kind(id); var none := []; var some := []; var at := {}
	for t: Train in w.trains.values():
		if t.timetable == null or t.lifecycle != "scheduled": continue
		var here := 0
		for leg: Dictionary in Chaos.way(w, t.timetable):
			if not Chaos.fits(w, kind, leg): continue
			var place: Dictionary = kind.site(w, leg, Disruptions._rng(["places", t.id]), {weather = {}, most = Chaos.CAP, train = t.id})
			if place.is_empty(): continue
			here += 1; at[place.where] = at.get(place.where, 0) + 1
		if here == 0: none.append(t.id)
		else: some.append(here)
	some.sort()
	print("PLACES %s: %d services have %d in the middle, %d have none: %s\n  %s" % [id, some.size(), some[some.size() / 2] if not some.is_empty() else 0, none.size(), " ".join(none), at])

## Why this kind may not be here, or "".
static func forbidden(w: RailWorld, kind: String, place: Dictionary, minutes: float) -> String:
	var e: Dictionary = w.graph.edges[place.edge]
	if kind == "chaos_points":
		if not preload("res://disruptions/roads.gd").every_way_stays(w, {place.points: place.lie}): return "it leaves a way without a road"
		if not w.dispatcher()._planner._adjacent_sections(w, preload("res://sim/line_frames.gd").by_code(w, place.station)).is_empty(): return "a single line at the station"
	elif not Places.station(w, place.edge).is_empty(): return "in a station"
	if place.s < 0.0 or place.s > e.length: return "off the track"
	if place.minutes > Chaos.CAP or (minutes < Chaos.SHORT and place.minutes > Chaos.SHORT_LASTS + .01): return "lasts %.0f min" % place.minutes
	if kind in ["chaos_works", "chaos_tree", "chaos_rockfall"]:
		if e.allowed_dir == 0: return "a closure on a single line"
		if Fracture.place_at(w, place.edge).is_empty(): return "trains cannot wait there"
	if kind == "chaos_flood" and e.allowed_dir == 0 and float(place.get("kmh", 20.0)) < 20.0: return "under 20 km/h on a single line"
	return ""
