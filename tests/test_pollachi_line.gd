extends RefCounted
## Line B of the extension (docs/extension-plan.md 9l): Palakkad Jn - Pollachi - Palani -
## Dindigul Jn, single, and the Pollachi - Podanur line, on by default since
## 22 December 2026 (`Kerala.pollachi_line`). Built from the mapped track by tools/maps/pollachi_line.py. Alone it ends in a
## portal beyond Akkaraipatti; with line A it joins Dindigul's north end (its plan).

const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Trial := preload("res://sim/trial_services.gd")

## The shipped further lines on, line B on, line A as asked; the switches as they were after.
static func build(line_a: bool) -> RailWorld:
	Kerala.todays_railway(false)
	Kerala.pollachi_line = true
	Kerala.dindigul_line = line_a
	var w := Kerala.build(true)
	Kerala.todays_railway()
	return w

static var _b: RailWorld
static var _ab: RailWorld
func world_b() -> RailWorld:
	if _b == null: _b = build(false)
	return _b
func world_ab() -> RailWorld:
	if _ab == null: _ab = build(true)
	return _ab

func test_the_line_is_built_with_the_others_and_its_switch_leaves_it_out():
	if Kerala.switch_on("pollachi_line"): return "pollachi_line is on with today's railway"
	Kerala.todays_railway(false)
	if not Kerala.switch_on("pollachi_line"): return "pollachi_line is off with the shipped railway"
	Kerala.pollachi_line = false
	var w := Kerala.build(true)
	Kerala.todays_railway()
	var ids: Array = w.scenery.lines.map(func(l): return str(l.id))
	if "pollachi" in ids or "podanur" in ids: return "Line B built with its switch off: %s" % [ids]
	if not Frames.by_code(w, "POY").is_empty(): return "Pollachi on the railway"
	for node in ["PGT_BR", "PTJ_QR"]:
		if w.graph.nodes.has(node): return node + " built with line B off"
	# Palakkad Jn's road 4 and Podanur Jn's road 4 keep their ladder ends.
	for road in ["PGT_P4", "PTJ_P4"]:
		var e: Dictionary = w.graph.edges[road]
		if str(e.a).ends_with("BR") or str(e.b).ends_with("QR"): return road + " ends on line B's node"
	return true

## Line B alone: its stations (Palakkad Town placed by hand), crossing loops and halts,
## Pollachi laid whole with the Podanur line its branch, the portal beyond Akkaraipatti,
## Palakkad Jn's road 4 and Podanur Jn's road 4 ending on their own turnouts.
func test_line_b_builds_alone_with_its_portal():
	var w := world_b()
	var ids: Array = w.scenery.lines.map(func(l): return str(l.id))
	if not ("pollachi" in ids and "podanur" in ids): return "Lines " + str(ids)
	if "dindigul" in ids: return "Line A built"
	var line: Dictionary = w.scenery.lines[ids.find("pollachi")]
	if line.codes.size() != 17: return "Line B stations %s" % [line.codes]
	for code in ["PGTN", "POY", "PLNI", "API", "CNV"]:
		if Frames.by_code(w, code).is_empty(): return code + " missing"
	if not Frames.by_code(w, "POY").has("plan"): return "Pollachi is not laid as a plan"
	if not w.graph.edges.has("API_PORTAL_D") and not w.graph.edges.has("API_PORTAL_U"): return "No portal beyond Akkaraipatti: " + str(w.graph.edges.keys().filter(func(e): return str(e).begins_with("API_")).slice(0, 8))
	for node in ["PGT_BR", "PTJ_QR"]:
		if not w.graph.nodes.has(node): return node + " missing"
	# Crossing stations hold a full-length train (565 m) on two roads; halts have one road.
	for code: String in line.codes:
		var st := Frames.by_code(w, code)
		var full: Array = st.platform_tracks.filter(func(r): return Berth.capacity(w, r) >= 565.0)
		if st.get("through_halt", false):
			if st.platform_tracks.size() != 1: return code + " halt with %d roads" % st.platform_tracks.size()
		elif full.size() < 2: return "%s: full-length roads %s" % [code, full]
	return true

func _ends(w: RailWorld, r: Dictionary, specs: Array) -> Variant:
	if not r.events.is_empty(): return "Events: " + str(r.events.slice(0, 4))
	if r.finished.size() != r.trains: return "Finished %s of %d by %s; longest waits %s" % [r.finished, r.trains, r.clock, r.longest]
	if not r.overspeed.is_empty(): return "Overspeed: " + str(r.overspeed.slice(0, 3))
	return true

## Line B alone: a Coimbatore-side train through Palakkad Jn onto line B, a Shoranur-side
## train reversing at Palakkad Jn, a Podanur - Dindigul-side train through Pollachi, and trains
## the other way crossing them on the single line; all by the dispatcher, without events.
func test_trains_run_line_b_reversing_at_palakkad_and_crossing():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := build(false)
	var specs := [
		["B1", "lhb", [["KJKD", -1], ["PGT", -1], ["POY", 1], ["PLNI", 1], ["API", 1]], "05:00"],
		["B2", "lhb", [["PLL", 1], ["PGT", 1, "R"], ["POY", 1], ["UDT", 1], ["PLNI", 1]], "05:20"],
		["B3", "lhb", [["PTJ", -1], ["CNV", -1], ["POY", 1], ["PLNI", 1], ["ODC", 1]], "05:10"],
		["B4", "lhb", [["API", -1], ["PLNI", -1], ["POY", -1], ["PGT", 1]], "05:05"],
		["B5", "memu3", [["PLNI", -1], ["PPTR", -1], ["MVRD", -1], ["UDT", -1], ["GMGM", -1], ["POY", -1], ["CNV", 1], ["PTJ", 1]], "05:15"]]
	for s in specs:
		if Trial.service(w, s[0], s[1], s[2], s[3], 60.0, true) == null: return "No service " + s[0]
	var r := Trial.audit(w, 6.0 * 3600.0, .5)
	var ok = _ends(w, r, specs)
	if ok is String: return ok
	if not r.edges.B1.has("PGT_BLEAD"): return "B1 did not run onto line B at Palakkad Jn"
	if not r.edges.B3.has("PTJ_QLEAD"): return "B3 did not leave Podanur by its line"
	return true

## With line A as well: line B ends on Dindigul's plan (the ring closes there); trains run
## Palakkad Jn - Dindigul - Madurai and Madurai - Dindigul - Pollachi - Podanur.
func test_with_line_a_line_b_joins_dindigul_and_trains_run_through():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := build(true)
	var ids: Array = w.scenery.lines.map(func(l): return str(l.id))
	if not ("pollachi" in ids and "dindigul" in ids): return "Lines " + str(ids)
	if w.graph.edges.has("API_PORTAL_D") or w.graph.edges.has("API_PORTAL_U"): return "The portal beyond Akkaraipatti with line A built"
	var specs := [
		["AB1", "lhb", [["PGT", -1, "", [4]], ["POY", 1], ["PLNI", 1], ["DG", -1], ["MDU", -1]], "05:00"],
		["AB2", "lhb", [["MDU", 1], ["DG", 1], ["PLNI", -1], ["POY", -1], ["CNV", 1], ["PTJ", 1, "", [4]]], "05:10"]]
	for s in specs:
		if Trial.service(w, s[0], s[1], s[2], s[3], 60.0, true) == null: return "No service " + s[0]
	var r := Trial.audit(w, 8.0 * 3600.0, .5)
	return _ends(w, r, specs)
