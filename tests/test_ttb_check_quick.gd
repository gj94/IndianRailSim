extends RefCounted
## The timetable builder's instant checks (checker.gd quick(), docs/tt-builder-check.md).
## Documents are booked from minimum_run() itself, so a "good" one is good on
## whatever the railway's speeds are, and each fault is put in on purpose.
const Checker := preload("res://tools/tt_builder/check/checker.gd")
const Network := preload("res://tools/tt_builder/check/network.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Dwell := preload("res://tools/tt_builder/check/dwell.gd")
const Document := preload("res://tools/tt_builder/core/document.gd")

## A service calling at `codes` ("CODE" stops, "CODE~" passes), from `dep`,
## every run booked at the minimum plus `share`, rounded up to the minute,
## standing `dwell` seconds at each stop.
static func booked(id: String, stock: String, codes: Array, dep: int, share: float = .12, dwell: int = 120) -> Dictionary:
	var s := Document.new_service(id, "", stock)
	var t := dep
	var previous_stop := true
	for i in codes.size():
		var code: String = str(codes[i]).trim_suffix("~")
		var passing: bool = str(codes[i]).ends_with("~")
		if i == 0:
			s.calls.append(Document.new_call(code, -1, t))
			continue
		var r := Checker.minimum_run(stock, [str(codes[i - 1]).trim_suffix("~"), code], previous_stop, not passing)
		assert(r.ok, r.error)
		t += int(ceilf(r.seconds * (1.0 + share) / 60.0) * 60.0)
		if passing:s.calls.append(Document.new_call(code, -1, t, "", true))
		elif i == codes.size() - 1:s.calls.append(Document.new_call(code, t, -1))
		else:
			s.calls.append(Document.new_call(code, t, t + dwell))
			t += dwell
		previous_stop = not passing
	return s

static func doc(services: Array) -> Dictionary:
	var d := Document.new_document("Checks test")
	d.services = services
	return d

static func of(findings: Array, kind: String, service: String = "") -> Array:
	return findings.filter(func(f): return f.kind == kind and (service.is_empty() or f.service == service))

static func errors(findings: Array) -> Array:
	return findings.filter(func(f): return f.severity == "error")

func test_a_well_booked_service_has_no_errors():
	var findings := Checker.quick(doc([booked("S1", "memu3", ["ERS", "KUMM", "AROR", "EZP"], 21600)]))
	if not errors(findings).is_empty():return "Errors: %s" % errors(findings)
	for f: Dictionary in findings:
		for key in ["service", "call_index", "severity", "kind", "message", "suggestion"]:
			if not f.has(key):return "Finding without %s: %s" % [key, f]
	return true

func test_running_too_fast_is_an_error_with_a_fix():
	var s := booked("S1", "memu3", ["ERS", "KUMM", "AROR"], 21600)
	var minimum := Checker.minimum_run("memu3", ["KUMM", "AROR"], true, true)
	# Book Kumbalam - Aroor at 80% of its minimum.
	var arr := int(s.calls[1].dep) + int(minimum.seconds * .8)
	s.calls[2].arr = arr
	var findings := Checker.quick(doc([s]))
	var fast := of(findings, "run_too_fast")
	if fast.size() != 1 or fast[0].call_index != 2 or fast[0].severity != "error":return "Expected one error at call 2: %s" % findings
	if absf(float(fast[0].detail.minimum_s) - minimum.seconds) > 1.0:return "Minimum %.1f s, minimum_run %.1f s" % [fast[0].detail.minimum_s, minimum.seconds]
	var fix: Dictionary = fast[0].suggestion
	if not fix.has("arr") or float(fix.arr) < float(s.calls[1].dep) + minimum.seconds * (1.0 + .07) - 1.0 or int(fix.arr) % 60 != 0:return "Fix %s" % fix
	s.calls[2].arr = int(fix.arr)
	if not of(Checker.quick(doc([s])), "run_too_fast").is_empty():return "The fix did not fix it"
	return true

## A speed limit by the clock that is lifted while the train is on its way: not too fast for the whole way under the
## night's limit, when it does most of the way under the day's.
func test_a_run_into_the_quicker_hours_is_not_too_fast():
	var m := Network.model(true)
	if m.timed.is_empty():return true
	var codes := ["PGT", "PTJ"]
	var fast := func(start: int) -> Array: return of(Checker.quick(doc([booked("S1", "lhb", codes, start, .02)])), "run_too_fast")
	if fast.call(2 * 3600).is_empty():return "By night the day's running time is too short, and nothing was said"
	var into: Array = fast.call(6 * 3600 - 600)
	if not into.is_empty():return "Into the day: %s" % into[0].message
	return true

func test_far_too_slow_is_a_warning():
	var s := booked("S1", "memu3", ["ERS", "KUMM", "AROR"], 21600)
	s.calls[2].arr = int(s.calls[1].dep) + 3600
	var slow := of(Checker.quick(doc([s])), "run_too_slow")
	if slow.size() != 1 or slow[0].severity != "warn" or slow[0].call_index != 2:return "Expected one warning at call 2: %s" % slow
	return true

func test_a_short_dwell_is_a_warning():
	var s := booked("S1", "icf", ["ERS", "AROR", "SRTL"], 21600)
	s.calls[1].dep = int(s.calls[1].arr) + 10
	var short := of(Checker.quick(doc([s])), "dwell_short")
	if short.size() != 1 or short[0].call_index != 1:return "Expected one at call 1: %s" % short
	var exchange: Array = Dwell.exchanges("S1", "icf", [true, false, false], "express")
	if float(short[0].detail.exchange_s) < 30.0 or float(short[0].suggestion.dep) < float(s.calls[1].arr) + float(short[0].detail.exchange_s):return "Exchange %s, fix %s" % [short[0].detail, short[0].suggestion]
	if exchange.size() != 3:return "Exchanges %s" % exchange
	return true

## A start at a station without a depot, and a train with time in hand that comes to the same road early: it is there before
## the rake is, and the start waits it out.
func test_a_start_whose_road_an_early_train_may_take():
	var a := booked("S1", "memu3", ["KTYM", "CGV"], 21600)
	var wanted := func(late: int, platform: String) -> Array:
		var b := booked("S2", "lhb", ["ETM", "KTYM", "CGV"], 21600, .02)
		var minutes: int = 21600 + 7 * 60 - int(b.calls[1].arr) # due 7 min after the start, whenever it could be there
		for c: Dictionary in b.calls:
			for key in ["arr", "dep"]:
				if float(c.get(key, -1)) >= 0:c[key] = int(c[key]) + minutes
		b.calls[0].dep = int(b.calls[0].dep) - late * 60
		b.calls[1].platform = platform
		a.calls[0].platform = "KTYM_P1"
		return of(Checker.quick(doc([a, b])), "start_road_wanted")
	var early: Array = wanted.call(5, "KTYM_P1")
	if early.size() != 1 or early[0].service != "S1" or early[0].severity != "warn":return "With 5 min in hand: %s" % [early]
	if not wanted.call(0, "KTYM_P1").is_empty():return "A train that cannot be early is said to be"
	if not wanted.call(5, "KTYM_P4").is_empty():return "A train to another platform takes this one"
	return true

func test_document_faults_are_left_to_validate():
	# Unknown stations, stock or platforms and bad times are the core's
	# Document.validate(); quick() notes the service as not checked, once.
	var s := booked("S1", "memu3", ["ERS", "KUMM", "AROR"], 21600)
	var cases := {
		station = func(x): x.calls[1].station = "NOWHERE",
		missing = func(x): x.calls[1].dep = -1,
		order = func(x): x.calls[2].arr = int(x.calls[1].dep) - 60,
		stock = func(x): x.stock = "steam",
		calls = func(x): x.calls = [x.calls[0]],
	}
	for name: String in cases:
		var broken: Dictionary = s.duplicate(true)
		cases[name].call(broken)
		var findings := Checker.quick(doc([broken]))
		if findings.size() != 1 or findings[0].kind != "not_checked" or findings[0].severity != "info":return "%s: %s" % [name, findings]
	# An unknown platform is checked as one the dispatcher chooses.
	var other: Dictionary = s.duplicate(true)
	other.calls[1].platform = "KUMM_P99"
	if not errors(Checker.quick(doc([other]))).is_empty():return "An unknown platform was not left to the dispatcher"
	if of(Checker.quick({"format": "ttb/1"}), "document").is_empty():return "A document without services passed"
	return true

func test_a_station_without_a_platform_this_way_is_an_error():
	# A station whose platforms serve only some of its roads: a stop running the
	# other way is caught (here Viranialur, a halt with a platform on one line).
	var m := Network.model(true)
	for code: String in m.stations:
		var st: Dictionary = m.stations[code]
		if not st.open or st.halt == false:continue
		var faces: Array = st.roads.filter(func(r): return m.roads[r].face)
		if faces.is_empty() or faces.size() == st.roads.size():continue
		# A road without a face, and the stations either side of it.
		for road: String in st.roads:
			if m.roads[road].face:continue
			for d in [1, -1]:
				if not Network.allows(m, road, d) or faces.any(func(r): return Network.allows(m, r, d)):continue
				var ahead: Array = m.links.get("%s|%d" % [road, d], [])
				# A station whose road leads into this one, running d.
				var before := ""
				for key: String in m.links:
					for link: Array in m.links[key]:
						if link[0] == road and int(link[1]) == d:before = m.roads[key.get_slice("|", 0)].station
				if ahead.is_empty() or before.is_empty():continue
				var after: String = m.roads[ahead[0][0]].station
				var s := Document.new_service("S1", "", "memu3")
				s.calls = [Document.new_call(before, -1, 21600), Document.new_call(code, 22800, 22860), Document.new_call(after, 24000, -1)]
				var found := of(Checker.quick(doc([s])), "station_no_platform")
				if found.size() != 1 or found[0].call_index != 1 or not found[0].suggestion.get("pass", false):return "%s (%s to %s): %s" % [code, before, after, Checker.quick(doc([s]))]
				return true
	return "No such station on the railway to test with"

func test_suggested_dwell():
	var local := Checker.suggested_dwell("memu3", "KUMM")
	var major := Checker.suggested_dwell("memu3", "ERS")
	if local < 30 or local % 15 != 0 or major < local:return "Dwells %d / %d" % [local, major]
	if Checker.suggested_dwell("steam", "ERS") != -1 or Checker.suggested_dwell("memu3", "NOWHERE") != -1:return "Unknown accepted"
	return true

func test_a_platform_too_short_is_an_error():
	# Any station road with a platform too short for a 22-coach express.
	var m := Network.model(true)
	var t := Running.train_for("icf")
	for road: String in m.roads:
		var info: Dictionary = m.roads[road]
		var station: Dictionary = m.stations[info.station]
		if not info.face or station.halt or Network.capacity(m, road) >= t.length:continue
		for d in [1, -1]:
			for link: Array in m.links.get("%s|%d" % [road, d], []):
				var other: String = m.roads[link[0]].station
				if not m.stations[other].roads.any(func(r): return m.roads[r].face and Network.capacity(m, r) >= t.length):continue
				var s := Document.new_service("S1", "", "icf")
				s.rake = "express"
				s.calls = [Document.new_call(info.station, -1, 21600, road), Document.new_call(other, 25200, -1)]
				var short := of(Checker.quick(doc([s])), "platform_short")
				if short.is_empty() or short[0].call_index != 0 or short[0].severity != "error":return "%s at %s not reported: %s" % [road, info.station, short]
				return true
	return "No short platform on the railway to test with"

func test_two_trains_on_one_platform_clash():
	var a := booked("S1", "memu3", ["ERS", "KUMM"], 21600)
	var b := booked("S2", "memu3", ["ERS", "KUMM"], 21900)
	a.calls[0].platform = "ERS_P1"
	b.calls[0].platform = "ERS_P1"
	var clash := of(Checker.quick(doc([a, b])), "platform_clash")
	if clash.size() != 1 or clash[0].service != "S2" or clash[0].detail.other != "S1":return "Expected S2 against S1: %s" % clash
	if not clash[0].suggestion.has("platform") or clash[0].suggestion.platform == "ERS_P1":return "No other platform offered: %s" % clash[0].suggestion
	b.calls[0].platform = clash[0].suggestion.platform
	if not of(Checker.quick(doc([a, b])), "platform_clash").is_empty():return "The other platform clashes too"
	return true

## A train that starts at `code` going `direction`, and what its platform is kept for.
static func kept_before(code: String, other: String) -> float:
	var road := ""
	var m := Network.model()
	for r: String in m.stations[code].roads:
		if m.roads[r].face and Network.capacity(m, r) > 300.0:
			road = r
			break
	# A second train that leaves the same road `gap` minutes earlier: the least gap that does not clash.
	for gap in range(2, 40):
		var a := booked("S1", "memu3", [code, other], 36000 - gap * 60)
		var b := booked("S2", "memu3", [code, other], 36000)
		a.calls[0].platform = road
		b.calls[0].platform = road
		if of(Checker.quick(doc([a, b])), "platform_clash").is_empty():return gap * 60.0
	return INF

func test_a_platform_is_kept_for_a_rake_as_the_game_brings_it():
	# Ways out with a depot road that way, and ways without at a station that has a depot.
	var m := Network.model()
	var with := -1.0
	var without := -1.0
	for i in range(1, m.order.size() - 1):
		var st: Dictionary = m.stations[m.order[i]]
		if not st.depot:continue
		for d in [1, -1]:
			var other: String = m.order[i + d]
			if not Checker.minimum_run("memu3", [st.code, other], true, true).ok or m.stations[other].s == st.s or signf(m.stations[other].s - st.s) != d or m.stations[other].line != st.line:continue
			if m.stations[other].roads.is_empty() or not m.stations[other].open:continue
			var kept := kept_before(st.code, other)
			if is_inf(kept):continue
			if float(st.depot_lead[str(d)]) == 0.0 and without < 0.0:without = kept
			elif float(st.depot_lead[str(d)]) == 720.0 and with < 0.0:with = kept
		if with >= 0.0 and without >= 0.0:break
	if with < 0.0 or without < 0.0:return "No station to test with: %s, %s" % [with, without]
	if with - without < 180.0:return "Kept %d s with a depot that way, %d s without" % [with, without]
	return true

func test_a_train_from_beyond_the_map_has_no_rake_to_make_ready():
	var a := booked("S1", "memu3", ["ERS", "KUMM"], 21600)
	var b := booked("S2", "memu3", ["ERS", "KUMM"], 21960)
	a.calls[0].platform = "ERS_P1"
	b.calls[0].platform = "ERS_P1"
	if of(Checker.quick(doc([a, b])), "platform_clash").size() != 1:return "Two starts 6 min apart do not clash"
	b.calls[0].edge_arr = 21900
	if not of(Checker.quick(doc([a, b])), "platform_clash").is_empty():return "A train from beyond the map is given time for a rake"
	return true

func test_opposing_trains_on_a_single_line_meet():
	# Kumbalam - Aroor is single line with no crossing place between.
	var down := booked("S1", "memu3", ["KUMM", "AROR"], 21600)
	var up := booked("S2", "memu3", ["AROR", "KUMM"], 21660)
	var meet := of(Checker.quick(doc([down, up])), "single_line_meet")
	if meet.size() != 1 or meet[0].severity != "error":return "Expected one meet: %s" % meet
	var waiting: Dictionary = up if meet[0].service == "S2" else down
	var fix: Dictionary = meet[0].suggestion
	if not fix.has("dep"):return "No fix: %s" % meet[0]
	var shift := int(fix.dep) - int(waiting.calls[0].dep)
	for c: Dictionary in waiting.calls:
		if int(c.arr) >= 0:c.arr = int(c.arr) + shift
		if int(c.dep) >= 0:c.dep = int(c.dep) + shift
	if not of(Checker.quick(doc([down, up])), "single_line_meet").is_empty():return "Still meeting after the fix"
	return true

func test_trains_crossing_at_a_station_do_not_meet():
	# Both stand at Aroor (two roads) at the same time and cross there.
	var down := booked("S1", "memu3", ["KUMM", "AROR", "EZP"], 21600, .12, 300)
	var at: int = down.calls[1].arr
	var up := booked("S2", "memu3", ["EZP", "AROR", "KUMM"], 0, .12, 300)
	var shift: int = at - int(up.calls[1].arr)
	for c: Dictionary in up.calls:
		if int(c.arr) >= 0:c.arr = int(c.arr) + shift
		if int(c.dep) >= 0:c.dep = int(c.dep) + shift
	var findings := Checker.quick(doc([down, up]))
	if not of(findings, "single_line_meet").is_empty():return "A crossing at Aroor read as a meet: %s" % of(findings, "single_line_meet")
	return true

func test_a_train_too_close_behind_another_is_caught():
	# Two trains a minute apart the same way on double line with block signals.
	var first := booked("S1", "memu3", ["TCR", "PUK~", "IJK"], 21600)
	var second := booked("S2", "memu3", ["TCR", "PUK~", "IJK"], 21660)
	first.calls[0].platform = "TCR_P1"
	var findings := Checker.quick(doc([first, second]))
	var close := of(findings, "headway") + of(findings, "headway_checked")
	if close.is_empty() or close[0].service != "S2":return "Not caught: %s" % findings
	var apart := booked("S2", "memu3", ["TCR", "PUK~", "IJK"], 21600 + 1200)
	findings = Checker.quick(doc([first, apart]))
	if not (of(findings, "headway") + of(findings, "headway_checked")).is_empty():return "Twenty minutes apart still too close: %s" % of(findings, "headway")
	return true

func test_quick_is_instant_for_fifty_services():
	var services := []
	var patterns := [["memu3", ["ERS", "KUMM", "AROR", "EZP", "TUVR"]], ["icf", ["ERS", "AROR", "SRTL", "ALLP"]],
		["lhb", ["TCR", "IJK~", "AWY", "ERN", "ERS"]], ["memu3", ["KTYM", "ETM", "PVRD", "TRTR", "ERS"]], ["vb16", ["ERS", "TCR", "SRR"]]]
	for i in 50:
		var p: Array = patterns[i % patterns.size()]
		services.append(booked("S%03d" % i, p[0], p[1], 18000 + i * 900))
	var d := doc(services)
	var cold := Time.get_ticks_usec()
	Checker.quick(d)
	var cold_ms := (Time.get_ticks_usec() - cold) / 1000.0
	# An edit: one service an hour later.
	for c: Dictionary in d.services[7].calls:
		if int(c.arr) >= 0:c.arr = int(c.arr) + 3600
		if int(c.dep) >= 0:c.dep = int(c.dep) + 3600
	var warm := Time.get_ticks_usec()
	Checker.quick(d)
	var warm_ms := (Time.get_ticks_usec() - warm) / 1000.0
	print("quick(): 50 services, first %.0f ms, after an edit %.0f ms" % [cold_ms, warm_ms])
	if warm_ms > 400.0:return "quick() took %.0f ms after an edit" % warm_ms
	return true

func test_prepare_leaves_no_thread_behind():
	Checker.prepare()
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 60000:
		if Checker.ready() and not Network.building() and Network._thread == null:return true
		OS.delay_msec(20)
	Checker.finish()
	return "prepare()'s thread was not joined: ready %s, thread %s" % [Checker.ready(), Network._thread]
