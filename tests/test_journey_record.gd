extends RefCounted
## The journey recorder, its assessment and the logbook (docs/journey-report.md): a good run,
## a late one that is the railway's fault and a badly driven one, each with the right report;
## that recording changes nothing on the railway; saving, damage and older versions.
const Drive := preload("res://tests/journey_drive.gd")
const Record := preload("res://game/journey_record.gd")
const Rules := preload("res://game/journey_assessment.gd")
const Logbook := preload("res://persistence/logbook.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const FOLDER := "res://.local/journey-tests/logbook"

func _area(report: Dictionary, id: String) -> Dictionary:
	for area in report.assessment.areas:
		if area.id == id: return area
	return {}

func _parts(report: Dictionary) -> float:
	return report.lost.railway + report.lost.driver + report.lost.auto + report.lost.station - report.won.driver - report.won.auto - report.won.station

## As JSON gives it back: every number a float.
func _plain(value) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value, "", true, true))

func _clean() -> Logbook:
	var folder := ProjectSettings.globalize_path(FOLDER)
	if DirAccess.dir_exists_absolute(folder):
		for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	elif FileAccess.file_exists(folder): DirAccess.remove_absolute(folder)
	return Logbook.new(FOLDER)

## A finished report without a railway: `gentle` stops of five.
func _report(service: String = "K9", gentle: int = 5) -> Dictionary:
	var r := Record.blank()
	r.erase("work")
	r.merge({uid = service + "-1", service = service, name = "Night Mail", origin = "Here", destination = "There", finished_at = "2026-12-22 10:00:00",
		end = {kind = "terminus", clock = 34000.0, place = "at F"}, end_late = 30.0}, true)
	r.time.driven = 3600.0; r.metres.driven = 50000.0; r.passengers = {carried = 700}
	for i in 6:
		r.calls.append({name = "ABCDEF"[i], kind = "stop", booked_arr = 30000.0 + i * 600, booked_dep = 30060.0 + i * 600, arr = 30010.0 + i * 600 if i > 0 else -1.0,
			dep = 30070.0 + i * 600 if i < 5 else -1.0, by = "driven" if i > 0 else "before", left_by = "driven", result = "served",
			offset = 2.0, final = .2 if i <= gentle else .9, peak = .5, emergency = false, early = 0.0})
	r.assessment = Rules.assess(r)
	return r

# --- Three runs ---------------------------------------------------------------------------

func test_a_good_run_is_told_so():
	var d := Drive.new(3); d.begin()
	if not d.finish(): return "K1 never arrived"
	var r := d.report()
	if r.assessment.tone != "good" or r.assessment.headline != "A well-driven run": return "headline: " + str(r.assessment)
	for area in r.assessment.areas:
		if area.grade != "good": return "marked down: " + str(area)
	var last: Dictionary = r.calls[-1]
	if last.result != "served" or last.by != "driven" or last.arr < 0.0: return "last call: " + str(last)
	if absf(last.offset) > 1.1 or last.final < 0.0 or last.final > .4: return "the stop: " + str(last)
	if r.calls[1].dep < r.calls[1].booked_dep: return "left early: " + str(r.calls[1])
	if r.time.auto > 0.0 or r.time.skipped > 0.0 or r.metres.driven < 5000.0: return "who drove: %s %s" % [r.time, r.metres]
	if r.passengers.get("carried", 0) <= 0: return "no passengers"
	return true if absf(_parts(r) - (r.end_late - r.start_late)) < .01 else "the lateness does not add up"

func test_a_late_railway_is_not_held_against_a_good_driver():
	var d := Drive.new(3)
	# Ten minutes late before the player has it, then held at a red starter for eight more.
	d.t.timetable.departure -= 600.0
	d.begin()
	while d.t.timetable.index < 1 or not d.t.timetable.at_stop: d.step()
	var starter: String = d.w.next_signal(d.t).id
	d.w.dispatcher().inhibited_signals[starter] = true
	if not d.w.is_red(starter): d.w.set_signal(starter, false)
	while d.w.clock_seconds() < d.t.timetable.release_time(): d.step()
	d.run(480)
	d.w.dispatcher().inhibited_signals.erase(starter)
	if not d.finish(): return "K1 never arrived"
	var r := d.report()
	if r.end_late < 600.0: return "the fixture is not late: %.0f s" % r.end_late
	if r.assessment.tone != "good" or not r.assessment.headline.ends_with("held up by the railway"): return "headline: " + r.assessment.headline
	if _area(r, "time").grade != "good" or r.lost.driver > 30.0: return "blamed the driver: %s %s" % [_area(r, "time"), r.lost]
	if r.lost.railway < 400.0: return "the wait is not the railway's: " + str(r.lost)
	if r.waits.is_empty() or r.waits[0].whose != "railway" or r.waits[0].seconds < 420.0: return "waits: " + str(r.waits)
	if not str(_area(r, "time").detail).contains("not yours"): return "said: " + str(_area(r, "time"))
	return true if absf(_parts(r) - (r.end_late - r.start_late)) < .01 else "the lateness does not add up"

func test_a_badly_driven_run_says_what_was_wrong():
	var d := Drive.new(4); d.begin()
	d.rough = true; d.run_through = 2
	# Away past a starter still at danger.
	d.w.dispatcher().operator_holds.K1 = true
	d.run(50); d.w.dispatcher().operator_holds.clear()
	if not d.finish(): return "K1 never arrived"
	var r := d.report()
	if r.assessment.tone != "poor" or r.assessment.headline != "A rough run": return "headline: " + str(r.assessment)
	if r.signals.is_empty() or r.signals[0].by != "driven" or not r.signals[0].held or _area(r, "signals").grade != "poor": return "signals: " + str(r.signals)
	if r.speed.over_s < 60.0 or Rules.kmh(r.speed.worst) < 12 or r.speed.place.is_empty() or _area(r, "speed").grade != "poor": return "speed: " + str(r.speed)
	if r.speed.gained < 15.0 or _area(r, "time").grade == "good": return "time won by speeding: %s %s" % [r.speed, _area(r, "time")]
	if r.calls[2].result != "missed" or _area(r, "stops").grade != "poor" or not _area(r, "stops").detail.contains(r.calls[2].name): return "stops: %s %s" % [r.calls[2], _area(r, "stops")]
	return true if Rules.stop_feel(r.calls[1]) == "hard" else "the stop: " + str(r.calls[1])

## With the real brake and the protection (game/cab_protection.gd): a driver who brakes in
## time and acknowledges is not marked down; one the protection had to brake for is, a little;
## one who passed a red signal is, and pays for the wait it cost.
func test_the_protection_is_judged_fairly():
	var said := {}
	for kind in ["good", "ignored", "danger"]:
		var d := Drive.new(2)
		d.w.cab = preload("res://game/cab_protection.gd").new(); d.w.cab.level = "strict" if kind == "danger" else "standard"
		d.hand_on.acknowledges = kind != "ignored"
		d.begin()
		var until := d.w.clock_seconds() + 5000.0
		var waited := false
		while not d.t.service_complete and d.w.clock_seconds() < until:
			var warn: Dictionary = d.t.cab.get("warn", {})
			if not warn.is_empty() and (kind != "ignored" or warn.left <= 0.0): d.w.cab.acknowledge(d.t)
			if kind == "danger" and not waited:
				# Away past the first starter, still at danger.
				d.w.dispatcher().operator_holds.K1 = true
				d.rough = true
				if d.t.cab.has("incident"): waited = true; d.rough = false; d.w.dispatcher().operator_holds.clear()
			if d.t.cab.get("penalty", {}).is_empty(): d.step(); continue
			d.t.controller = 0.0 # off power, as the panel asks
			d.w.step(Drive.STEP); d.record.observe(d.w, "driven")
		if not d.t.service_complete: return "%s: K1 never arrived: %s" % [kind, d.t.cab]
		said[kind] = d.report()
	var good: Dictionary = said.good; var ignored: Dictionary = said.ignored; var danger: Dictionary = said.danger
	if good.assessment.headline != "A well-driven run" or _area(good, "signals").grade != "good" or good.protection.service + good.protection.ignored > 0: return "good: %s %s" % [good.assessment, good.protection]
	if ignored.protection.ignored < 1 or _area(ignored, "signals").grade not in ["fair", "poor"] or not _area(ignored, "signals").detail.contains("not acknowledged"): return "ignored: %s %s" % [_area(ignored, "signals"), ignored.protection]
	if danger.signals.size() != 1 or danger.signals[0].held or not danger.signals[0].sent_back or _area(danger, "signals").grade != "poor": return "danger: %s" % [danger.signals]
	if not _area(danger, "signals").detail.contains("sent it back"): return "danger: " + _area(danger, "signals").detail
	var wait: Array = danger.waits.filter(func(x): return x.reason == "control")
	if wait.is_empty() or wait[0].whose != "driver" or wait[0].seconds < 290.0: return "the wait for control: " + str(danger.waits)
	if danger.lost.driver < maxf(60.0, danger.lost.railway): return "the time lost is not the driver's: " + str(danger.lost)
	return true if absf(_parts(danger) - (danger.end_late - danger.start_late)) < .01 else "the lateness does not add up"

func test_the_rules_for_the_protection():
	var r := _report()
	r.protection = {service = 2, emergency = 0, ignored = 0}
	if _area({assessment = Rules.assess(r)}, "signals").grade != "fair": return "twice in an hour"
	r.protection.ignored = 1
	if _area({assessment = Rules.assess(r)}, "signals").grade != "poor": return "three times in an hour"
	r.time.driven = 7200.0
	if _area({assessment = Rules.assess(r)}, "signals").grade != "fair": return "three times in two hours"
	r.protection = {service = 0, emergency = 1, ignored = 0}; r.emergency_brakes = 1
	if _area({assessment = Rules.assess(r)}, "signals").grade != "poor": return "the emergency brake"
	r.erase("protection"); r.emergency_brakes = 0 # a report from before there was any
	return true if _area({assessment = Rules.assess(r)}, "signals").grade == "good" else "an older report"

func test_standing_with_a_clear_signal_is_the_drivers_loss():
	var d := Drive.new(2); d.begin()
	d.recording = false
	# Away at last twelve minutes after the booked time, the road clear long since.
	while d.w.clock_seconds() < d.t.timetable.release_time() + 720.0:
		d.w.step(Drive.STEP); d.record.observe(d.w, "driven")
	d.recording = true
	if not d.finish(): return "K1 never arrived"
	var r := d.report()
	if r.lost.driver < 500.0: return "not the driver's: " + str(r.lost)
	if r.waits.is_empty() or r.waits[0].whose != "driver" or r.waits[0].reason != "clear": return "waits: " + str(r.waits)
	return true if _area(r, "time").grade == "poor" or r.end_late <= Rules.TO_TIME else str(_area(r, "time"))

# --- The recorder only looks -------------------------------------------------------------------

func test_the_day_is_the_same_with_the_recorder_on_or_off():
	var states := []
	for on in [false, true]:
		var w := preload("res://sim/layouts/kerala_coast.gd").build_traffic()
		w.dispatcher().enabled = true
		w.dispatcher().predictive.asynchronous = false
		var records := []
		if on:
			for id in w.trains.keys():
				if not Record.recordable(w, id): continue
				var record := Record.new(); record.begin(w, id); records.append(record)
			if records.size() < 10: return "too few trains on record"
		for i in 3000:
			w.step(.1)
			for record in records:
				record.observe(w, "driven")
				if i % 1000 == 0: Rules.assess(record.report(w, ""))
		states.append(var_to_bytes(Snapshot.capture(w)))
		if on and not records.any(func(r): return r.data.metres.driven > 1500.0): return "nothing moved"
	return true if states[0] == states[1] else "the railway differs"

# --- Who drove, skips, saves ------------------------------------------------------------------------

func test_the_ais_driving_and_a_skip_are_told_apart_and_not_judged():
	var d := Drive.new(4); d.begin()
	d.run(120); d.ai()
	while d.t.timetable.index < 1 or not d.t.timetable.at_stop: d.step()
	d.recording = false
	var skip := preload("res://sim/time_skip.gd").new(d.w)
	if not skip.to_stop("K1", 2).ok: return "no skip"
	while not skip.done: skip.step()
	d.recording = true
	d.record.observe(d.w, "auto", true)
	d.hand()
	if not d.finish(): return "K1 never arrived"
	var r := d.report()
	if r.calls[1].by != "auto" or r.calls[2].by != "skipped" or r.calls[3].by != "driven": return "by: " + str(r.calls.map(func(c): return c.by))
	if r.calls[2].arr < 0.0 or r.calls[1].dep < 0.0: return "a skipped call lost its times: " + str(r.calls[1]) + str(r.calls[2])
	if r.time.skipped < 60.0 or r.time.auto < 60.0 or r.time.driven < 120.0: return "times: " + str(r.time)
	if absf(r.time.skipped + r.time.auto + r.time.driven - (r.end.clock - r.start_clock)) > .01: return "the time does not add up"
	return true if Rules.driven_stops(r).size() == 1 else "judged a stop the player did not make"

func test_saving_in_mid_journey_keeps_the_record_going():
	var straight := Drive.new(2); straight.begin()
	var broken := Drive.new(2); broken.begin()
	broken.run(300)
	var saved: Dictionary = bytes_to_var(var_to_bytes(Snapshot.capture(broken.w, {journey_records = broken.record.data})))
	var loaded := Snapshot.restore(saved)
	if not loaded.ok: return loaded.reason
	broken.w = loaded.world; broken.t = loaded.world.trains.K1
	broken.record = Record.new()
	if not broken.record.resume(loaded.session.journey_records): return "the record did not resume"
	if not straight.finish() or not broken.finish(): return "K1 never arrived"
	var a := straight.report(); var b := broken.report()
	for key in ["uid", "started_at"]: a.erase(key); b.erase(key)
	return true if JSON.stringify(a, "", true, true) == JSON.stringify(b, "", true, true) else "the reports differ:\n%s\n%s" % [a, b]

func test_a_save_without_a_record_begins_one_from_its_load():
	var d := Drive.new(3)
	d.recording = false
	while d.t.timetable.actual_departures[1] < 0.0: d.step()
	d.run(60)
	d.begin("old_save"); d.recording = true
	if not d.finish(): return "K1 never arrived"
	var r := d.report()
	if r.calls[0].by != "before" or r.calls[1].by != "before" or r.calls[1].arr < 0.0: return "earlier calls: " + str(r.calls)
	if r.calls[2].by != "driven" or r.start_call != 2: return "later calls: " + str(r.calls[2])
	var words: String = preload("res://game/journey_pages.gd").start_words(r)
	return true if words.contains("saved by a version") else "said: " + words

func test_a_broken_record_in_a_save_is_refused_not_trusted():
	var record := Record.new()
	for bad in [null, "text", {}, {service = "K1"}, {service = "K1", calls = []}, {service = "K1", calls = [1, 2]}, {service = "K1", calls = [{name = "A"}, {name = "B"}], index = 9}, {service = "K1", calls = [{name = "A"}, {name = "B"}], version = 99}]:
		if record.resume(bad): return "accepted " + str(bad)
	return true

# --- Ends and other trains ------------------------------------------------------------------------------

func test_a_train_leaving_the_map_ends_at_the_boundary():
	const Boundary := preload("res://tests/test_boundary_services.gd")
	var layout := Drive.Kerala.build(true)
	var built: Dictionary = preload("res://sim/service_pack.gd").build(Boundary.new().definition(layout, true, false))
	if not built.ok: return built.reason
	var w: RailWorld = built.world
	w.dispatcher().enabled = true
	var record := Record.new(); record.begin(w, "THROUGH")
	for i in 12000:
		w.step(.1); record.observe(w, "driven")
		if not record.ended(w).is_empty(): break
	if record.ended(w) != "boundary": return "never left: " + w.trains.THROUGH.status
	var r := record.report(w, "boundary")
	r.assessment = Rules.assess(r)
	if r.calls[-1].arr < 0.0 or r.calls[-1].kind != "pass": return "the edge: " + str(r.calls[-1])
	if not Rules.driven_stops(r).is_empty(): return "the edge of the map counted as a stop"
	return true if r.assessment.summary.begins_with("Left the map") else r.assessment.summary

func test_an_overtake_is_seen_from_both_trains():
	Drive.Kerala.mapped_roads_requests += 1
	var w := preload("res://tests/overtake_fixture.gd").build()
	Drive.Kerala.mapped_roads_requests -= 1
	w.dispatcher().enabled = true
	# The express starts from the station behind.
	preload("res://tests/overtake_fixture.gd").on_approach(w, "K3")
	var slow := Record.new(); slow.begin(w, "K1")
	var fast := Record.new(); fast.begin(w, "K3")
	for i in 9000:
		w.step(.1); slow.observe(w, "driven"); fast.observe(w, "driven")
		if not slow.data.passes.is_empty() and not fast.data.passes.is_empty(): break
	if slow.data.passes.size() != 1 or fast.data.passes.size() != 1: return "passes: %s %s" % [slow.data.passes, fast.data.passes]
	if slow.data.passes[0].kind != "overtaken" or slow.data.passes[0].other != "K3": return str(slow.data.passes)
	return true if fast.data.passes[0].kind == "overtook" and fast.data.passes[0].other == "K1" else str(fast.data.passes)

# --- The rules ---------------------------------------------------------------------------------------------

func test_the_rules_grow_with_the_drive_and_end_to_time_is_good_timekeeping():
	var r := _report()
	r.end_late = 600.0; r.lost.driver = 400.0
	if _area({assessment = Rules.assess(r)}, "time").grade != "fair": return "400 s in an hour"
	r.time.driven = 7200.0
	if _area({assessment = Rules.assess(r)}, "time").grade != "good": return "400 s in two hours"
	r.time.driven = 3600.0; r.end_late = 20.0
	if _area({assessment = Rules.assess(r)}, "time").grade != "good": return "to time in the end"
	r.calls[2].early = 90.0
	return true if _area({assessment = Rules.assess(r)}, "time").grade == "fair" else "leaving early"

func test_time_won_by_speeding_or_a_stop_left_out_earns_no_good():
	var time := func(r: Dictionary) -> Dictionary: return _area({assessment = Rules.assess(r)}, "time")
	# To time at the end, half a minute of it by speeding.
	var r := _report()
	r.calls[-1].arr = r.calls[-1].booked_arr + 30.0; r.end_late = 30.0
	if time.call(r).grade != "good": return "the fixture"
	r.speed.gained = 40.0; r.won.driver = 40.0
	if time.call(r).grade != "fair" or not time.call(r).detail.contains("speeding") or time.call(r).line.contains("won back"): return "speeding: " + str(time.call(r))
	# A few seconds are nobody's trick.
	r.speed.gained = 10.0
	if time.call(r).grade != "good": return "ten seconds"
	# A stop run through: its booked minute and the braking for it.
	r = _report(); r.calls[-1].arr = r.calls[-1].booked_arr + 10.0; r.end_late = 10.0
	r.calls[2].result = "missed"; r.calls[2].arr = -1.0; r.calls[2].dep = -1.0
	if time.call(r).grade != "fair" or not time.call(r).detail.contains("leaving out C"): return "a missed stop: " + str(time.call(r))
	# The railway's doing, or the AI's, is not held against the driver.
	r.calls[2].by = "auto"
	if time.call(r).grade != "good": return "missed by the AI"
	# And much of it is worse than Fair.
	r.speed.gained = 700.0; r.won.driver = 60.0
	return true if time.call(r).grade == "poor" else "eleven minutes: " + str(time.call(r))

func test_too_little_driving_is_not_judged():
	var r := _report()
	r.time.driven = 40.0; r.time.auto = 5000.0
	for call in r.calls: call.by = "auto"
	var result := Rules.assess(r)
	return true if not result.judged and result.areas.all(func(a): return a.grade == "none") else str(result)

# --- The logbook ----------------------------------------------------------------------------------------------

func test_the_logbook_keeps_a_report_as_it_was():
	var book := _clean()
	var r := _report()
	var filed := book.add(r)
	if not filed.ok: return filed.reason
	if not book.add(r).ok or DirAccess.get_files_at(FOLDER).size() != 1: return "a retry filed it twice"
	var read := book.read(filed.id)
	if not read.ok: return read.reason
	r.version = Logbook.VERSION
	if _plain(read.report) != _plain(Record.filled(r, Logbook.shape())): return "changed on the way:\n%s\n%s" % [read.report, r]
	return true if book.entries().rows.size() == 1 else "not listed"

func test_a_damaged_report_costs_only_itself():
	var book := _clean()
	var ids := []
	for i in 4:
		var r := _report("K%d" % i); r.finished_at = "2026-12-22 10:00:0%d" % i
		ids.append(book.add(r).id)
	# One cut short, one with a changed figure, one that is not a report at all.
	var whole := FileAccess.get_file_as_string(book.path(ids[0]))
	FileAccess.open(book.path(ids[0]), FileAccess.WRITE).store_string(whole.left(whole.length() / 2))
	FileAccess.open(book.path(ids[1]), FileAccess.WRITE).store_string(FileAccess.get_file_as_string(book.path(ids[1])).replace("Night Mail", "Night Male"))
	FileAccess.open(FOLDER + "/noise.journey", FileAccess.WRITE).store_buffer(PackedByteArray([0, 255, 3, 200]))
	var kept := book.entries()
	if kept.rows.map(func(r): return r.id) != [ids[3], ids[2]]: return "rows: " + str(kept.rows.map(func(r): return r.id))
	if kept.unreadable.size() != 3 or DirAccess.get_files_at(FOLDER).size() != 5: return "unreadable: " + str(kept.unreadable)
	# And the next journey is still filed.
	var next := _report("K8"); next.finished_at = "2026-12-22 11:00:00"
	return true if book.add(next).ok and book.entries().rows.size() == 3 else "nothing more could be filed"

func _write(book: Logbook, name: String, data: Dictionary) -> void:
	var body := JSON.stringify(data)
	FileAccess.open(book.path(name), FileAccess.WRITE).store_string("%s\n%s\n%s" % [Logbook.MAGIC, body.sha256_text(), body])

func test_older_reports_are_read_and_newer_ones_left_alone():
	var book := _clean()
	book.add(_report())
	# Version 0: fewer fields, no assessment.
	_write(book, "20250101-old", {version = 0, uid = "old", service = "K2", name = "Old Mail", finished_at = "2025-01-01 09:00:00",
		time = {driven = 900.0}, calls = [{name = "A"}, {name = "B", by = "driven", result = "served", final = .1, arr = 100.0}]})
	_write(book, "20300101-new", {version = 99, service = "K3", calls = [], anything = {}})
	var kept := book.entries()
	if kept.rows.size() != 2 or kept.newer != 1 or not kept.unreadable.is_empty(): return "%d rows, %d newer, %s" % [kept.rows.size(), kept.newer, kept.unreadable]
	var old: Dictionary = kept.rows[1].report
	if old.service != "K2" or not old.waits is Array or old.time.auto != 0.0 or not old.assessment.has("headline"): return "old: " + str(old)
	return true if FileAccess.file_exists(book.path("20300101-new")) else "the newer file is gone"

func test_a_report_written_but_not_put_in_place_is_found():
	var book := _clean()
	var filed := book.add(_report())
	DirAccess.rename_absolute(ProjectSettings.globalize_path(book.path(filed.id)), ProjectSettings.globalize_path(book.path(filed.id) + ".tmp"))
	return true if book.entries().rows.size() == 1 and FileAccess.file_exists(book.path(filed.id)) else "lost"

func test_totals_and_bests():
	var book := _clean()
	var r := _report("K1"); r.finished_at = "2026-12-20 10:00:00"; book.add(r)
	r = _report("K2", 3); r.finished_at = "2026-12-21 10:00:00"; r.metres.driven = 90000.0; r.assessment = Rules.assess(r); book.add(r)
	# K1 finished again from an earlier save: the same journey, counted once, both kept.
	r = _report("K1"); r.finished_at = "2026-12-22 10:00:00"; book.add(r)
	var rows: Array = book.entries().rows
	var sum := Logbook.totals(rows)
	if rows.size() != 3 or sum.journeys != 2 or roundi(sum.driven_m) != 140000 or sum.stops != 10 or sum.gentle != 8 or sum.passengers != 1400: return str(sum)
	var bests := {}
	for best in Logbook.bests(rows): bests[best.title] = best
	if bests["Longest drive"].service != "K2" or bests["Most stops, all gentle"].service != "K1": return str(bests)
	return true
