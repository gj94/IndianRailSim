extends SceneTree
## Tries to lock up the stations with mapped passing loops (docs/whole-map/loops.md): on the whole
## map, traffic by chance over one stretch of it, both ways, stopping trains and through trains of
## every length mixed closely, some with disruptions. Every train must reach its last call and no
## safety rule be broken. It also counts what the loops are for (docs/whole-map/dispatch.md):
##   face    a stopping train that called on a road without a platform (never)
##   main    through trains by the main of their own direction, and by another road, "free" where
##           nothing stood on their main when they came by, "slow" under 50 km/h
##   <godot> --headless --path . --script res://tools/loops_lockup.gd --
##     [--from-station=TCR] [--to-station=CKI] [--from=0] [--to=20] [--trains=12] [--spread=40]
##     [--disrupt=0] [--rules=short_main:0,...] [--limit=240] [--say] [--order] [--watch=X8,S3]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Frames := preload("res://sim/line_frames.gd")
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
var _lengths := {}
const STEP := .1
## stock, booked km/h, priority, stops at every station
const KINDS := [["memu3", 60.0, 30, true], ["icf", 75.0, 55, false], ["lhb", 90.0, 75, false], ["vb16", 95.0, 95, false], ["lhb", 60.0, 60, true]]

func _initialize() -> void: call_deferred("run")

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var failed := 0; var done := 0
	var sums := {main = 0, other = 0, free = 0, slow = 0, face = 0}
	for seed_value in range(int(_arg("from", "0")), int(_arg("to", "20"))):
		var report := once(seed_value)
		done += 1
		for key in sums: sums[key] += int(report.get(key, 0))
		if not report.ok: failed += 1
		if not report.ok or "--say" in OS.get_cmdline_user_args():
			print("%s %d: %s\n  %s" % ["ok  " if report.ok else "FAIL", seed_value, report.text, "\n  ".join(report.notes)])
	print("LOOPS %s-%s: %d runs, %d failed, %d rings opened; %s" % [_arg("from-station", "TCR"), _arg("to-station", "CKI"), done, failed, _opened, sums])
	quit(1 if failed > 0 else 0)

func once(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("loops %d" % seed_value)
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Trial.steady(w)
	for pair in _arg("rules").split(",", false): w.dispatcher().rules[pair.get_slice(":", 0)] = pair.get_slice(":", 1) == "1"
	w.clock_start = 9.75 * 3600.0
	var codes := []
	# (Between the two, whichever comes first on the map.)
	var all: Array = w.stations.map(func(st): return st.code)
	var ends := [all.find(_arg("from-station", "TCR")), all.find(_arg("to-station", "CKI"))]
	assert(not ends.has(-1), "no such station")
	ends.sort()
	for i in range(ends[0], ends[1] + 1): codes.append(all[i])
	if seed_value == int(_arg("from", "0")): print("STATIONS ", " ".join(codes))
	var report := {ok = false, text = "", notes = [], main = 0, other = 0, free = 0, slow = 0, face = 0}
	var through := {} # train -> true: calls nowhere on the way
	for i in int(_arg("trains", "12")):
		var kind: Array = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		var dir := 1 if rng.randf() < .5 else -1
		# --ways=NJT:1,NCJ:1R,AAY:1;...: each train takes one of these ways instead, its calls with their
		# direction, R where it changes ends (a junction its trains come to and leave on one side), @5
		# booked on platform 5 (where only some roads lead to the next line).
		var ways: PackedStringArray = _arg("ways").split(";", false)
		var way: PackedStringArray = ways[rng.randi_range(0, ways.size() - 1)].split(",") if not ways.is_empty() else PackedStringArray()
		var calls: Array = (codes if kind[3] else [codes[0], codes[-1]]).map(func(c): return _call(w, c, dir, kind[0])).filter(func(c): return not c.is_empty())
		if not ways.is_empty():
			calls = Array(way).map(func(c): return _call(w, c.get_slice(":", 0), int(c.get_slice(":", 1).get_slice("@", 0).trim_suffix("R")), kind[0]))
			for k in calls.size():
				if calls[k].is_empty(): continue
				if way[k].get_slice("@", 0).ends_with("R"): calls[k][2] = "R"
				if "@" in way[k]: calls[k][3] = [int(way[k].get_slice("@", 1))]
			if calls.has([]): report.notes.append("no road for %s on %s" % [kind[0], ",".join(way)]); continue
		elif dir == -1: calls.reverse()
		var id := "%s%d" % ["S" if kind[3] else "X", i]
		var minute := rng.randi_range(0, int(_arg("spread", "40")))
		var t := Services.service(w, id, kind[0], calls, "10:%02d" % minute if minute < 60 else "11:%02d" % (minute - 60), kind[1], true)
		if t == null: report.notes.append(id + " cannot be booked"); continue
		t.dispatch_priority = kind[2]
		if not kind[3]: through[id] = true
	w.dispatcher().enabled = true
	Disruptions.choose(w, {mode = "one", seed = seed_value})
	var starts := []
	var kinds := Registry.kinds().keys()
	for i in int(_arg("disrupt", "0")): starts.append([rng.randf_range(1200.0, 4200.0), kinds[rng.randi_range(0, kinds.size() - 1)]])
	starts.sort_custom(func(a, b): return a[0] < b[0])
	var seen: int = w._event_seq; var unsafe := []; var moved := {}; var at := {}
	var limit := float(_arg("limit", "240")) * 60.0
	while w.time < limit:
		while not starts.is_empty() and w.time >= starts[0][0]:
			var next: Array = starts.pop_front()
			var made: Dictionary = w.disruptions.start(next[1], {})
			report.notes.append("%s %s %s" % [w.clock_text(), next[1], made.run.place if made.ok else made.reason])
		for i in int(1.0 / STEP): w.step(STEP)
		if _arg("watch") != "": _watch(w)
		_nameless(w)
		if "--order" in OS.get_cmdline_user_args(): _still_an_order(w, codes)
		for e: Dictionary in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append(e.text)
		seen = w._event_seq
		for t: Train in w.active_trains():
			if t.service_complete:
				if t.speed < .01:
					t.lifecycle = "stored"; t.path = []
					# (It is off the railway here at once, which no train is in play.)
					for held in w.dispatch_holds.keys():
						if held == t.id or w.dispatch_holds[held].get("other", "") == t.id: w.dispatch_holds.erase(held)
				continue
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, w.clock_seconds()]
			var road: String = t.path[0].edge
			var st := Frames.platform_station(w, road)
			var last: Array = at.get(t.id, ["", 0.0])
			if last[0] == road: last[1] = maxf(last[1], t.speed); continue
			if last[0] != "" : _note(w, t, last, through.has(t.id), codes, report)
			var main := "%s_P%d" % [road.get_slice("_P", 0), 1 if t.path[0].dir == 1 else 2]
			at[t.id] = [road if not st.is_empty() else "", t.speed, str(w.occupancy().get(main, "")) if main != road else ""]
		if starts.is_empty() and w.trains.values().all(func(t): return t.service_complete): break
	var left := w.trains.values().filter(func(t): return not t.service_complete)
	var openings: Dictionary = w.dispatcher()._planner.way_out.openings
	for note in openings: _opened += 1; print("RING %d %s at %s, refused by: %s\n      ring: %s" % [seed_value, note, str(snappedf(openings[note][0] / 3600.0, .01)), openings[note][1], openings[note][2]])
	if not unsafe.is_empty(): report.text = "safety: " + "; ".join(unsafe.slice(0, 3))
	elif not left.is_empty(): report.text = "%d trains never arrived\n%s" % [left.size(), Trial.told(Trial.waiting(w, moved, 0.0))]
	else: report.ok = true; report.text = "all arrived after %d min" % roundi(w.time / 60.0)
	for text in _nobody: print("%d NOBODY NAMED %d s, first %s: %s" % [seed_value, _nobody[text][0], _nobody[text][1], text])
	_nobody.clear()
	return report

var _shut_in := ""
## --order: tells the second from which no order gets every train off the single line any more
## (sim/way_out.gd, asked of the railway as it is), and where each train then stood or was let to.
func _still_an_order(w: RailWorld, codes: Array) -> void:
	var planner = w.dispatcher()._planner
	var way_out = planner.way_out
	var part := {} # (of the first station with one: a halt on the single line has none)
	for code: String in codes:
		part = way_out._part(w, planner, code)
		if not part.is_empty(): break
	if part.is_empty(): return
	var trains: Array = way_out._trains(w, planner, part, null, {})
	var given: int = way_out.stats.given_up
	var shut := "" if way_out._order(part, trains) else ",".join(way_out._stuck)
	if way_out.stats.given_up > given: print("%s the search gave up, %d trains" % [w.clock_text(), trains.size()])
	if (shut == "") == (_shut_in == ""): return
	_shut_in = shut
	print("%s:%02d %s" % [w.clock_text(), int(w.clock_seconds()) % 60, "an order remains again" if shut == "" else "NO ORDER for " + shut])
	if shut == "": return
	for t: Train in planner.trains_on_part(w, part.key, part.stations.keys(), part.sections.keys(), null):
		var steps := []
		var place: Dictionary = way_out._place(w, planner, way_out._way(w, planner, t))
		if not place.is_empty() and part.stations.has(place.station): steps = way_out._way_on(w, planner, part, t, place).map(func(x): return "%s/%d" % [part.stations.find_key(x[2]), x[3]])
		print("    %s on %s let to %s, then %s" % [t.id, t.path[0].edge if not t.path.is_empty() else "-", place, " ".join(steps)])
	for note in way_out.refusals: print("    refused so far: %s %s" % [note, way_out.refusals[note]])

## Every hold must end by itself or name the trains it waits for, or no ring of waits is seen
## (WayOut._ring): what a train is told that has stood over two minutes with nobody named, and how often
## (once a second). The holds that end by a clock of their own are left out; so are orders to hold.
var _nobody := {}
const CLOCKED := ["Booked departure", "Operator hold", "Signal ", "Continuing beyond"]
func _nameless(w: RailWorld) -> void:
	for t: Train in w.active_trains():
		var state: Dictionary = w.dispatcher().states.get(t.id, {})
		if t.service_complete or t.speed > .1 or state.get("status", "") not in ["held", "blocked", "waiting", "attention"] or not state.get("blockers", []).is_empty(): continue
		if w.dispatcher().waited_seconds(w, t) < 120.0 or (w.disruptions != null and not w.disruptions.reason(t.id).is_empty()): continue
		var text: String = str(state.reason)
		if CLOCKED.any(func(c): return text.begins_with(c)): continue
		if not _nobody.has(text):
			_nobody[text] = [0, "%s %s on %s" % [w.clock_text(), t.id, t.path[0].edge]]
			for st: Dictionary in w.stations: # the roads of the station it is about, and who has them
				if not (" " + str(st.name) + ":") in text: continue
				for road: String in st.platform_tracks:
					var holder: String = w.route_holder(road)
					_nobody[text][1] += "; %s %s %s %s face %.1f" % [road, w.occupancy().get(road, "-"), w.signals[holder].owner if holder != "" else "-", w.dispatcher().future_clearances.owner(road), st.platform_details.get(road, {}).get("platform_width", 0.0)]
		_nobody[text][0] += 1

var _opened := 0
var _seen := {}
## --watch=X8,S3: a line each time what the dispatcher says of one of these changes, with every
## road it could take and what it counts against each.
func _watch(w: RailWorld) -> void:
	for id in _arg("watch").split(","):
		var t: Train = w.trains.get(id)
		if t == null or t.path.is_empty(): continue
		var state: Dictionary = w.dispatcher().states.get(id, {})
		var next: Dictionary = w.next_signal(t)
		var text := "%s %s hold %s" % [state.get("status", ""), state.get("reason", ""), w.dispatch_holds.get(id, {}).get("other", "-")]
		if _seen.get(id, "") == text: continue
		_seen[id] = text
		var roads := []
		for c in state.get("alternatives", []): roads.append("%s %d%s%s" % [c.option.edges[-1].edge, clampi(roundi(c.cost), -99999, 99999), " HOLD " + str(c.hold.get("other", "")) if not c.hold.is_empty() else "", " (" + c.reason + ")" if c.reason != "" else ""])
		text += "; " + ", ".join(roads)
		print("%s:%02d %s %s:%d %d km/h | %s" % [w.clock_text(), int(w.clock_seconds()) % 60, id, t.path[0].edge, t.head_s, roundi(t.speed * 3.6), text])

## A call at `code`, on a road of the train's own side that holds it; [] where there is none.
func _call(w: RailWorld, code: String, dir: int, stock: String) -> Array:
	var length: float = _lengths.get(stock, 0.0)
	if length == 0.0:
		var t := Train.new("L", 1); Stock.configure(t, stock, ""); length = t.length; _lengths[stock] = length
	var st := Frames.by_code(w, code)
	var fit: Array = st.platform_tracks.filter(func(r): return w.graph.allows(r, dir) and float(st.platform_details[r].get("platform_width", 0.0)) > 0.0 and Berth.capacity(w, r) >= length)
	var own: Array = fit.filter(func(r): return str(st.platform_details[r].get("lane", "")) == ("D" if dir == 1 else "U"))
	if not own.is_empty(): fit = own
	if fit.is_empty(): return []
	return [code, dir, "", st.platform_details[fit[0]].get("platform_numbers", [int(fit[0].get_slice("_P", 1))]).map(func(n): return int(n))]

## What a train did on a road it has left: `last` [road, greatest speed there].
func _note(w: RailWorld, t: Train, last: Array, through: bool, codes: Array, report: Dictionary) -> void:
	var code: String = last[0].get_slice("_P", 0)
	if code == codes[0] or code == codes[-1]: return
	var st := Frames.by_code(w, code)
	if st.through_halt: return
	if not through:
		if float(st.platform_details[last[0]].get("platform_width", 0.0)) <= 0.0: report.face += 1; report.notes.append("%s %s called on %s, no platform" % [w.clock_text(), t.id, last[0]])
		return
	var own: bool = last[0].get_slice("_P", 1) == ("1" if t.path[0].dir == 1 else "2")
	report["main" if own else "other"] += 1
	if not own or last[1] < 50.0 / 3.6: report.notes.append("%s %s by %s at %d km/h%s" % [w.clock_text(), t.id, last[0], roundi(last[1] * 3.6), "" if own else ", its main " + ("free" if last[2] == "" else "taken by " + last[2])])
	if not own and last[2] == "": report.free += 1
	if last[1] < 50.0 / 3.6: report.slow += 1
