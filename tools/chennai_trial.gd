extends SceneTree
## A small traffic trial on the railway into Chennai as laid (docs/chennai/map.md): Chengalpattu - Tambaram - Egmore -
## Beach with made-up trains at the density published for the South line (suburban.md 2.3): suburban trains that
## call everywhere on the suburban pair, fast ones on the express pair, expresses to and from Egmore. Trains end and
## go out again as another where a later one starts at that station (first in, first out). No train is a real one.
##   <godot> --headless --path . --script res://tools/chennai_trial.gd -- --hour=quiet|peak [--hours=1] [--say] [--cleared=40: seconds until a rake that goes no further is taken away; left out, it stays or goes to its yard]
##       [--yards=off: without the yards] [--forms=off|all|emu: which rakes go out again, all] [--starts=free: no booked starting roads] [--fast=40: km/h the fast ones are booked at]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Clock := preload("res://sim/world_clock.gd")
const Trial := preload("res://tests/disruption_trial.gd")
const Turnround := preload("res://sim/turnround.gd")
const Line := preload("res://tests/test_chennai_line.gd")
const SOUTH := ["CGL", "PWU", "SKL", "MMNK", "CTM", "POTI", "GI", "UPM", "VDR", "PRGL", "TBM"]
## Trains an hour [towards Beach, from Beach]. Past Guindy that makes 4 and 4 suburban trains in the quiet hour, 12 and 7
## in the peak; past Potheri 2 and 2, 6 and 3. Expresses: assumed, more than really run in the EMUs' peak.
const TRAFFIC := {quiet = {all = [2, 2], town = [2, 2], fast = [0, 0], express = [1, 1]}, peak = {all = [2, 3], town = [6, 4], fast = [4, 0], express = [3, 2]}}
## Booked: Beach - Tambaram and Tambaram - Chengalpattu an hour each (2.4), an express 70 km/h.
const EMU_KMH := 40.0
const TURN := 8.0 # (minutes at least between two services of one rake)
var w: RailWorld
var groups := {}
var made := []

func _initialize() -> void: call_deferred("run")
static func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback
static func _tt(t: Train): return t.timetable if t.completed_timetable == null else t.completed_timetable
static func calls(codes: Array, dir: int) -> Array:
	var there := codes.duplicate()
	if dir < 0: there.reverse()
	return there.map(func(c): return [c, dir])

func put(group: String, stock: String, codes: Array, dir: int, count: int, first: float, hours: float, roads: Array) -> int:
	var missing := 0
	for i in int(count * hours):
		var stops := calls(codes, dir)
		if not roads.is_empty() and option("starts") != "free": stops[0] = [stops[0][0], dir, "", [roads[i % roads.size()]]]
		# (not a clockface: up to a minute and a half to either side)
		var at := first + i * 3600.0 / count + ((i * 37 + codes.size()) % 7 - 3) * 30.0
		var id := "%s%s%02d" % [group.left(1).to_upper(), "U" if dir > 0 else "D", i]
		var t := Services.service(w, id, stock, stops, Clock.format_time(at), 70.0 if stock != "emu" else float(option("fast", str(EMU_KMH))) if group == "fast" else EMU_KMH, true)
		if t == null: missing += 1; print("   not booked: ", id, " ", codes); continue
		t.dispatch_priority = 75 if group == "express" else 45 if group == "fast" else 40
		if stock == "emu":
			for k in range(1, t.timetable.stops.size() - 1): t.timetable.stops[k].dwell_minutes = 0.5
		var name := "%s, %s" % [group, "to the city" if dir > 0 else "from the city"]
		if not groups.has(name): groups[name] = []
		groups[name].append(t); made.append(t)
	return missing

## The railway without the yards into which rakes go here: they stay where they end.
func without_yards() -> void:
	for road: String in w.depots.keys():
		if str(w.depots[road].station) in Line.YARDS: w.depots.erase(road)
	for list: String in ["turn_starts", "turn_yards", "shunt_yards"]:
		for code: String in Line.YARDS: w.scenery.get(list, {}).erase(code)
	w.scenery.erase("turn_starts")

## Rakes go out again: each start takes the rake that has stood longest at that station.
func link() -> int:
	var linked := 0; var which := option("forms", "all")
	if which == "off": return 0
	var ends: Array = made.duplicate(); ends.sort_custom(func(a, b): return a.timetable.planned_arrival(a.timetable.stops.size() - 1) < b.timetable.planned_arrival(b.timetable.stops.size() - 1))
	var starts: Array = made.duplicate(); starts.sort_custom(func(a, b): return a.timetable.departure < b.timetable.departure)
	for next: Train in starts:
		for ending: Train in ends:
			if ending.timetable.stops[-1].has("forms") or ending.stock_kind != next.stock_kind or (which == "emu" and not next.can_change_ends): continue
			if Turnround.link(w, ending, next, TURN).is_empty(): linked += 1; break
	return linked

func run() -> void:
	Line.on(); w = Kerala.build(true)
	Trial.steady(w); w.clock_start = 27000.0; # (half an hour before the first trains: their rakes come out of the yards)
	if option("yards", "on") == "off": without_yards()
	w.dispatcher().enabled = true
	var hour := option("hour", "quiet"); var hours := float(option("hours", "1")); var n: Dictionary = TRAFFIC[hour]
	var all: Array = SOUTH + Line.SUBURBAN + ["MSB"]; var town: Array = ["TBM"] + Line.SUBURBAN + ["MSB"]
	var missing := 0; var from := 29100.0
	missing += put("all", "emu", all, 1, n.all[0], from, hours, []) + put("all", "emu", all, -1, n.all[1], from + 200, hours, [6, 7])
	missing += put("town", "emu", town, 1, n.town[0], from + 100, hours, [9, 10, 1]) + put("town", "emu", town, -1, n.town[1], from + 620, hours, [7, 6])
	if n.fast[0] > 0: missing += put("fast", "emu", ["CGL", "TBM", "MBM", "MS"], 1, n.fast[0], from + 400, hours, [])
	missing += put("express", "lhb", ["CGL", "TBM", "MS"], 1, n.express[0], from + 650, hours, []) + put("express", "lhb", ["CGL", "TBM", "MS"], -1, n.express[1], from + 500, hours, [1, 6])
	Line.off()
	var cleared := float(option("cleared")) if option("cleared") != "" else INF
	var linked := link(); var seen := 0; var unsafe := []; var moved := {}; var queued := {}; var most := 0; var third := {}; var strayed := {}; var why := {}; var whom := {}; var begun_late := {}; var checked := 0.0; var came_out := {}; var empties := {}; var empty_who := {}; var went_in := {}; var stood := {}; var standing_now := {}; var entered := {}; var balance := {}; var lowest := {}; var highest := {}
	while w.time < (hours + 4.0) * 3600.0 and made.any(func(t): return not t.service_complete):
		w.step(.1)
		for e in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append("%s %s" % [w.clock_text(), e.text])
		seen = w._event_seq
		if w.time - checked < 1.0: continue
		checked = w.time; var now := w.clock_seconds(); most = maxi(most, w.active_trains().size())
		if int(checked) % 60 == 0:
			for t: Train in made:
				if _tt(t).actual_departures[0] < 0 and now > t.timetable.departure + 300.0:
					var it := "%s (%s) at %s: %s" % [t.id, t.lifecycle, t.path[0].edge, str(t.status) if t.lifecycle != "active" else str(w.dispatcher().states.get(t.id, {}).get("reason", ""))]
					for o: Train in w.active_trains():
						if o != t and o.path.any(func(q): return q.edge == t.path[0].edge): it += " · there: %s%s" % [o.id, " (goes on as %s)" % o.timetable.stops[-1].forms if o.timetable != null and o.timetable.stops[-1].has("forms") else ""]
					begun_late[it] = begun_late.get(it, 0) + 1
		standing_now.clear()
		for t: Train in w.active_trains():
			var head: String = t.path[0].edge
			if w.depots.has(head):
				var yard := head.get_slice("_ROAD", 0); standing_now[yard] = standing_now.get(yard, 0) + 1; stood[yard] = maxi(stood.get(yard, 0), standing_now[yard])
				if t.service_complete and not entered.has(t.id) and str(t.depot.get("phase", "")) == "stabled":
					entered[t.id] = head; balance[yard] = balance.get(yard, 0) + 1; highest[yard] = maxi(highest.get(yard, 0), balance[yard])
			if str(t.depot.get("phase", "")) == "positioning" and not came_out.has(t.id):
				var from_yard := str(t.depot.road).get_slice("_ROAD", 0)
				came_out[t.id] = str(t.depot.road); balance[from_yard] = balance.get(from_yard, 0) - 1; lowest[from_yard] = mini(lowest.get(from_yard, 0), balance[from_yard])
			elif t.service_complete and str(t.depot.get("phase", "")) in ["working", "stabled"]: went_in[t.id] = str(t.depot.get("road", ""))
			for part in t.path:
				if part.edge.begins_with("CGL_SKL_M") or part.edge.begins_with("SKL_GI_M") or part.edge.begins_with("GI_TBM_M"): third[t.id] = true
			if t.id.left(1) in ["E", "F"] and not t.service_complete and not Line.on_the_suburban_pair({head: true}).is_empty(): strayed[t.id] = head
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, now]
			elif t.speed < .05 and t.service_complete and now - moved[t.id][1] > 300.0 and not w.depots.has(head):
				var held := "%s: %s (to %s)" % [head, str(w.dispatcher().states.get(t.id, {}).get("reason", "")) if t.depot.get("phase", "") == "working" else t.status, t.depot.get("road", "")]
				empties[held] = empties.get(held, 0.0) + 1.0
				if not empty_who.has(held): empty_who[held] = {}
				empty_who[held][t.id] = true
			elif t.speed < .05 and not t.service_complete and not (t.timetable != null and t.timetable.at_stop and now < t.timetable.release_time() + 30.0):
				var st := Services.Frames.platform_station(w, head); var place: String = ("before " + head if st.is_empty() else str(st.code)) + (" north" if t.path[0].dir > 0 else " south")
				queued[place] = queued.get(place, 0.0) + 1.0
				var said := "%s: %s" % [place, str(w.dispatcher().states.get(t.id, {}).get("reason", ""))]
				why[said] = why.get(said, 0.0) + 1.0
				if not whom.has(said): whom[said] = {}
				whom[said][t.id] = true
			# (rakes that form no other train go to the shed, which is not laid: taken away, before the game sets them a route to the next shed it knows, 130 km away)
			if t.service_complete and t.speed < .01 and now - _tt(t).actual_arrivals[-1] > cleared and Turnround.forms(w, t) == null: t.lifecycle = "stored"
	var left: Array = made.filter(func(t): return not t.service_complete)
	print("TRIAL %s, %.1f h: %d trains, %d not booked, %d rakes went out again; at most %d at once; %d never arrived, unsafe %d; %d used the third line; expresses or fast trains on the suburban pair: %s" % [hour, hours, made.size(), missing, linked, most, left.size(), unsafe.size(), third.size(), strayed])
	for name: String in groups:
		var late := []; var begun := []
		for t: Train in groups[name]:
			var tt = _tt(t); var last: int = tt.stops.size() - 1
			if tt.actual_arrivals[last] < 0: continue
			late.append((tt.actual_arrivals[last] - tt.planned_arrival(last)) / 60.0); begun.append((tt.actual_departures[0] - tt.departure) / 60.0)
		late.sort(); begun.sort()
		if not late.is_empty(): print("   %-24s %2d of %2d arrived: minutes late at the end %.1f best, %.1f middle, %.1f worst; left late %.1f middle, %.1f worst" % [name, late.size(), groups[name].size(), late[0], late[late.size() / 2], late[-1], begun[begun.size() / 2], begun[-1]])
	var tally := func(them: Dictionary) -> String:
		var sums := {}
		for id: String in them: var yard: String = str(them[id]).get_slice("_ROAD", 0); sums[yard] = sums.get(yard, 0) + 1
		return ", ".join(sums.keys().map(func(y): return "%s %d" % [y, sums[y]]))
	print("   yards: rakes out of them: %s; on their way in: %s; arrived there: %s; most standing at once: %s" % [tally.call(came_out), tally.call(went_in), tally.call(entered), stood])
	# The game takes a rake off the map ten minutes after it was stabled and lets one appear on a free road when a train starts.
	# Counted here as if none did: the rakes a yard must hold when the trial begins, and the most that would then stand in it.
	for yard: String in balance:
		print("   %s: %d roads; %d rakes must stand there at the start, at most %d would stand there at once" % [yard, w.depots.keys().filter(func(r): return str(r).begins_with(yard + "_")).size(), -lowest.get(yard, 0), highest.get(yard, 0) - lowest.get(yard, 0)])
	var sent_away: Array = went_in.keys().filter(func(id): return w.depots.has(went_in[id]) and not str(w.depots[went_in[id]].station) in Line.YARDS)
	print("   sent away for want of a yard road here: %d: %s" % [sent_away.size(), " ".join(sent_away.map(func(id): return "%s to %s" % [id, went_in[id]]))])
	var in_place: Array = made.filter(func(t): return not came_out.has(t.id) and not _tt(t).stops[0].has("formed_by") and _tt(t).actual_departures[0] >= 0)
	print("   started on their platform, out of no yard: %d: %s" % [in_place.size(), " ".join(in_place.map(func(t): return "%s %s" % [t.id, _tt(t).stops[0].block]))])
	print("   rakes that ended and still stand in a station: ", " ".join(w.active_trains().filter(func(t): return t.service_complete and not w.depots.has(t.path[0].edge)).map(func(t): return "%s %s (%s)" % [t.id, t.path[0].edge, t.status])))
	var places: Array = queued.keys(); places.sort_custom(func(a, b): return queued[a] > queued[b])
	print("   waited (minutes of all trains, beyond their calls): ", ", ".join(places.slice(0, 14).map(func(p): return "%s %.0f" % [p, queued[p] / 60.0])))
	if "--say" in OS.get_cmdline_user_args():
		var reasons: Array = why.keys(); reasons.sort_custom(func(a, b): return why[a] > why[b])
		for q: String in reasons.slice(0, 16): print("      %5.1f min  [%s] %s" % [why[q] / 60.0, " ".join(whom[q].keys()), q])
		var holds: Array = empties.keys(); holds.sort_custom(func(a, b): return empties[a] > empties[b])
		print("   empty rakes that stood longer than five minutes:")
		for q: String in holds.slice(0, 16): print("      %5.1f min  [%s] %s" % [empties[q] / 60.0, " ".join(empty_who[q].keys()), q])
	for q: String in begun_late:
		if begun_late[q] > 3: print("      not off after 5 minutes: %d min  %s" % [begun_late[q], q])
	print("   on the third line: ", " ".join(third.keys()))
	if not unsafe.is_empty(): print("   ", unsafe.slice(0, 6))
	if not left.is_empty(): print(Trial.told(Trial.waiting(w, moved, 0.0)).left(4000))
	quit()
