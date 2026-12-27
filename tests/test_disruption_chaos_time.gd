extends RefCounted
## Whose time it is, with chaos on the way (docs/chaos-screens.md): what another platform, a wait and a slow stretch cost is
## the disruption's; what the driver loses himself stays his. T1 of the small double line, driven by hand.
const Trial := preload("res://tests/disruption_trial.gd")
const Drive := preload("res://tests/journey_drive.gd")
const Record := preload("res://game/journey_record.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
const Facts := preload("res://game/disruption_facts.gd")

## The whole journey: {report, other, held, slow}. `idles`: seconds he stands on at each stop although he could go. `wound`: the
## desk has the points wound over as soon as the man is there.
func _journey(kind: String = "", metres: float = 0.0, rng_seed: int = 1, idles: float = 0.0, wound: bool = false) -> Dictionary:
	var w: RailWorld = Trial.small_line()
	var t: Train = w.trains.T1
	t.timetable.stops[1].minutes_from_origin = 520.0 / 60.0 # no slack: that is what the run takes, so that nothing lost is hidden
	t.automatic = false; w.dispatcher().manual_service = "T1"
	var record := Record.new(); record.begin(w, "T1")
	var hand := Drive.Hand.new(w, t)
	var found := {other = false, held = false, slow = false, reason = "", late = 0.0}
	var free := 0.0
	for i in 72000:
		if i == 600 and not kind.is_empty():
			preload("res://disruptions/control.gd").choose(w, {mode = "chaos", level = "full", service = "T1", seed = rng_seed, empty = true})
			var put := Chaos.put(w, "T1", "%s@%d" % [kind, metres])
			if not put.ok: found.reason = put.reason; return found
		if t.timetable.at_stop:
			var ahead := w.next_signal(t)
			free = free + .1 if w.clock_seconds() > t.timetable.release_time() + 1.0 and not ahead.is_empty() and not w.is_red(ahead.id) else 0.0
			if free > 0.0 and free < idles: t.controller = -1.0
			else: hand.drive(.1)
		else: free = 0.0; hand.drive(.1)
		w.step(.1)
		record.observe(w, "driven")
		if t.service_complete: break
		if w.disruptions == null or i % 10 != 0: continue
		for run in w.disruptions.active_runs():
			if wound and run.stage == "worked by hand" and not run.data.has("test_wound"): run.data.test_wound = run.kind().order(run).ok
			elif run.data.get("test_wound", false) and run.stage == "worked by hand" and not run.data.has("test_slow"):
				run.data.test_slow = true # as on a real railway, where the pieces beside points are short
				run.limit_speed(run.place.tracks.keys(), 15.0)
			found.held = found.held or "T1" in w.disruptions.chaos.holds(run.number())
			found.slow = found.slow or t.path.any(func(p): return w.disruptions.edge_speed.has(p.edge))
			found.other = found.other or not preload("res://game/disruption_sources/points.gd").elsewhere(w, run, t).is_empty()
	found.report = record.report(w, "terminus" if t.service_complete else "")
	return found

func test_nothing_of_it_is_the_drivers():
	var plain: Dictionary = _journey().report
	var seen := {}
	for row in [["points", 2500.0, 1], ["points", 2500.0, 1, 0.0, true], ["works", 2500.0, 3]]:
		var one: Dictionary = _journey.callv(row)
		if not one.reason.is_empty(): return one.reason
		if row[0] == "points" and not one.other or row.size() > 3 and not one.slow: return "%s: another platform %s, slow %s" % [row, one.other, one.slow]
		for what in ["other", "held", "slow"]: if one[what]: seen[what] = true
		var lost: Dictionary = one.report.lost
		if lost.driver > plain.lost.driver + 5.0 or lost.railway < 40.0: return "%s: %s, without it %s (%s)" % [row, lost, plain.lost, one.keys().filter(func(k): return one[k] is bool and one[k])]
	return true if seen.size() == 3 else "not all of it was met: %s" % [seen.keys()]

func test_what_he_loses_himself_stays_his():
	var good := _journey("works", 2500.0, 3)
	var slack := _journey("works", 2500.0, 3, 150.0)
	if not good.reason.is_empty(): return good.reason
	var more: float = slack.report.lost.driver - good.report.lost.driver
	return true if more > 90.0 else "150 s idle at each stop cost him %.0f s: %s, good %s" % [more, slack.report.lost, good.report.lost]

## At a signal stuck at red he is told what the man does, and one time that is kept: let past, or mended. Leave that the desk gives at once
## waits until the man has been there a minute, and the card says why.
func test_the_failed_signal_says_what_he_waits_for():
	for how in [[true, false], [false, false], [false, true]]: # mended while he stands there; asks for leave at once
		var w: RailWorld = Trial.small_line()
		for i in 60: w.step(1.0)
		preload("res://disruptions/control.gd").choose(w, {mode = "chaos", level = "full", service = "T1", seed = 3, empty = true})
		var put := Chaos.put(w, "T1", "signal@2500")
		if not put.ok: return put.reason
		var told := []; var times := {}; var stood := 0.0; var went := 0.0
		for i in 1500:
			w.step(1.0)
			var run = w.disruptions.run(put.number)
			if run == null: went = went if went > 0.0 else w.clock_seconds(); break
			if run.data.get("stopped", -1.0) < 0.0 and run.data.has("mends"): run.data.mends = how[0]; run.data.at_signal = run.now() + 900.0 # the train is sooner there than the man
			for row in Facts.driver(w, "T1").filter(func(r): return r.run == put.number):
				if row.state in ["ahead", "caution"]: continue
				if row.state == "road_set": went = went if went > 0.0 else w.clock_seconds(); continue
				if stood == 0.0: stood = w.clock_seconds()
				var words: String = "%s %s %s" % [row.text, row.now, row.next]
				if told.is_empty() or told[-1] != words: told.append(words)
				for at in RegEx.create_from_string("\\d\\d:\\d\\d").search_all(words): times[at.get_string()] = preload("res://sim/world_clock.gd").parse_time(at.get_string())
				if how[1] and not row.answers.is_empty(): Facts.answer(w, row.answers[0].id)
		var all := " / ".join(told)
		if times.is_empty() or went <= stood: return "%s: %s" % [how, all]
		if not how[1] and (times.size() != 1 or absf(times.values()[0] + 30.0 - went) > 60.0): return "%s: went %.0f, told %s" % [how, went, all]
		if how[1] and (went - stood < 60.0 or times.values().any(func(at): return absf(at + 30.0 - went) > 60.0)): return "%s: stood %.0f, went %.0f: %s" % [how, stood, went, all]
		for part in (["has to be there first", "has just come"] if how[1] else ["on his way", "is working on it", "should work again" if how[0] else "Control lets you past"]):
			if part not in all: return "%s: no word of '%s' in %s" % [how, part, all]
	return true

## Another platform is said once to each: to the driver by his card alone, aboard by one announcement, and to those who wait at that
## station by one line, until the train is in.
func test_another_platform_is_said_once_to_each():
	var w: RailWorld = Trial.small_line()
	var t: Train = w.trains.T1
	for i in 60: w.step(1.0)
	preload("res://disruptions/control.gd").choose(w, {mode = "chaos", level = "full", service = "T1", seed = 1, empty = true})
	var put := Chaos.put(w, "T1", "points@2500")
	if not put.ok: return put.reason
	var cards := {}; var aboard := 0; var seq := 0; var platform := {}
	for i in 1500:
		w.step(1.0)
		for row in Facts.driver(w, "T1"): if row.run == put.number: cards[row.title + "|" + row.now] = true
		for said in Facts.aboard(w, "T1", seq):
			seq = said.seq
			if " comes in on " in said.text: aboard += 1
		var here: bool = t.timetable.index > 1 or (t.timetable.index == 1 and t.timetable.at_stop)
		for line in Facts.platform(w, ["T1"], put.place.station): if here: return "said on the platform when it is in: " + line
		for line in Facts.platform(w, ["T1"], put.place.station): platform[line] = true
		if not Facts.platform(w, ["T1"], "CPM").is_empty() and w.disruptions.chaos.holds(put.number).is_empty(): return "said at another station"
		if here: break
	if cards.size() != 1 or aboard != 1 or platform.size() != 1: return "card %s, aboard %d, platform %s" % [cards.keys(), aboard, platform.keys()]
	return true if Facts.on_his_card(w, put.number, "T1") and not Facts.on_his_card(w, put.number, "T3") else "the words of control are not kept back for him alone"
