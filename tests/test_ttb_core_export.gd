extends RefCounted
## The timetable builder's bridge to the game (docs/tt-builder.md, "Playing it in
## the game"): a document as the game's service pack, checked by the game itself.
const Document := preload("res://tools/tt_builder/core/document.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")
const Builder := preload("res://tools/tt_builder/core/catalogue_build.gd")
const Pack := preload("res://sim/service_pack.gd")
const SAMPLE := "res://tools/tt_builder/samples/ernakulam-thrissur.ttb.json"

static var _world: RailWorld

static func cat():
	return preload("res://tests/test_ttb_core_catalogue.gd").cat()

static func world() -> RailWorld:
	if _world == null:_world = Builder.shipped_world()
	return _world

static func _service(id: String, stock: String, calls: Array, extra := {}) -> Dictionary:
	var doc := Document.new_document("Export test")
	var s := Document.new_service(id, "", stock)
	s.calls = calls
	s.merge(extra, true)
	doc.services.append(s)
	return doc

func test_the_sample_exports_and_the_game_accepts_it():
	var loaded := Document.load_file(SAMPLE)
	var made := Export.to_pack(loaded.doc, cat(), world(), true)
	if not made.ok:return "Export failed: %s %s" % [made.error, made.findings]
	var pack: Dictionary = made.pack
	if pack.format != "train-game-services" or pack.layout != "kerala_coast" or not pack.boundary_network or pack.dispatcher != "predictive":return "Pack envelope: %s" % pack.keys()
	if pack.services.size() != loaded.doc.services.size() or pack.world_start != "05:00:00":return "Pack: %d services from %s" % [pack.services.size(), pack.world_start]
	if pack.layout_signature != Pack.signature(world()):return "Pack is not for the shipped railway"
	for k in pack.services.size():
		var s: Dictionary = pack.services[k]
		var doc_service: Dictionary = loaded.doc.services[k]
		var stopping: Array = doc_service.calls.filter(func(c): return not c["pass"])
		if s.stops.size() != stopping.size():return "%s has %d stops for %d calls" % [s.id, s.stops.size(), stopping.size()]
		for j in s.stops.size():
			var stop: Dictionary = s.stops[j]
			if stop.block.get_slice("_P", 0) != stopping[j].station:return "%s stops at %s for %s" % [s.id, stop.block, stopping[j].station]
			if not stopping[j].platform.is_empty() and (stop.block != stopping[j].platform or not stop.has("platforms")):return "%s did not keep its platform at %s" % [s.id, stopping[j].station]
		var booked_arrival: float = Document.parse_time(s.departure) + s.stops[-1].minutes_from_origin * 60.0
		if absf(booked_arrival - stopping[-1].arr) > .5:return "%s arrives at %.0f, booked %d" % [s.id, booked_arrival, stopping[-1].arr]
	var by_id := {}
	for s: Dictionary in pack.services:by_id[s.id] = s
	if by_id.S101.priority != 30 or by_id.S201.priority != 55 or by_id.S301.priority != 95:return "Priorities: %s %s %s" % [by_id.S101.priority, by_id.S201.priority, by_id.S301.priority]
	if by_id.S201.rake != "express" or by_id.S301.speed_limit_kmh != 130.0 or by_id.S101.speed_limit_kmh != 110.0:return "Rake or speed caps wrong"
	return true

func test_a_written_pack_reads_back_in_the_game():
	var loaded := Document.load_file(SAMPLE)
	var path := "user://tt_builder_tests/sample.pack.json"
	var written := Export.write_pack(loaded.doc, cat(), path, world(), false)
	if not written.ok:return written.error
	var decoded: Dictionary = Builder.on_shipped_railway(func(): return Pack.decode(FileAccess.get_file_as_string(path)))
	if not decoded.ok:return "The game does not read the pack: " + decoded.reason
	if decoded.world.trains.size() != loaded.doc.services.size() or not decoded.world.dispatcher().predictive.enabled:return "Decoded world differs"
	var t: Train = decoded.world.trains["S201"]
	if absf(t.timetable.departure - 25500.0) > .001 or t.timetable.stops.size() != 7:return "S201 decoded as %s, %d stops" % [t.timetable.departure, t.timetable.stops.size()]
	return true

func test_a_pass_off_the_shortest_way_becomes_a_technical_stop():
	# Ernakulam to Kollam runs by the coast; passing Kottayam makes it run inland.
	var doc := _service("V1", "lhb", [Document.new_call("ERS", -1, 36000), Document.new_call("KTYM", -1, 39000, "", true), Document.new_call("QLN", 44000, -1)])
	var made := Export.to_pack(doc, cat(), world(), false)
	if not made.ok:return "Export failed: %s %s" % [made.error, made.findings]
	var stops: Array = made.pack.services[0].stops
	if stops.size() != 3 or stops[1].block.get_slice("_P", 0) != "KTYM" or not stops[1].get("technical", false):return "Stops: %s" % [stops.map(func(s): return s.block)]
	if absf(stops[1].minutes_from_origin - 50.0) > .001 or stops[1].dwell_minutes != 0.0:return "Technical stop at %s min, %s min" % [stops[1].minutes_from_origin, stops[1].dwell_minutes]
	if not made.findings.any(func(f): return f.kind == "technical_stop" and f.call_index == 1):return "No finding for the technical stop"
	# A pass on the shortest way stays a pass.
	var coast := _service("V2", "lhb", [Document.new_call("ERS", -1, 36000), Document.new_call("ALLP", -1, 39000, "", true), Document.new_call("QLN", 44000, -1)])
	var plain := Export.to_pack(coast, cat(), world(), false)
	if not plain.ok or plain.pack.services[0].stops.size() != 2:return "A pass on the way became a stop"
	# A pass off the way where a train cannot stop (a cabin) cannot be kept.
	var cabin := _service("V5", "lhb", [Document.new_call("ERS", -1, 36000), Document.new_call("ERSD", -1, 36300, "", true), Document.new_call("QLN", 44000, -1)])
	var refused := Export.to_pack(cabin, cat(), world(), false)
	if refused.ok or not refused.findings.any(func(f): return f.call_index == 1 and "add a stop on the way" in f.message):return "Cabin pass: %s" % [refused.findings]
	return true

func test_an_unreachable_booked_platform_is_named():
	# Thrissur's platform 1 road cannot be reached from the south.
	var doc := _service("V3", "memu3", [Document.new_call("ERS", -1, 36000), Document.new_call("TCR", 40000, -1, "TCR_P1")])
	var made := Export.to_pack(doc, cat(), world(), false)
	if made.ok:return "Exported a platform the train cannot reach"
	var f: Array = made.findings.filter(func(x): return x.kind == "no_route")
	if f.size() != 1 or not "booked platform at Thrissur" in f[0].message or f[0].call_index != 1:return "Findings: %s" % [made.findings]
	# Structural errors stop the export before the railway is used.
	var broken := _service("V4", "memu3", [Document.new_call("ERS", -1, 36000)])
	if Export.to_pack(broken, cat(), null, false).ok:return "Exported a service with one call"
	return true

func test_classes_rakes_and_speed_caps():
	var calls := [Document.new_call("ERS", -1, 36000), Document.new_call("TCR", 40000, -1)]
	var local := _service("L1", "icf", calls.duplicate(true), {"class": "local"})
	var made := Export.to_pack(local, cat(), world(), false)
	if not made.ok:return made.error
	var s: Dictionary = made.pack.services[0]
	if s.rake != "passenger" or s.priority != 30 or s.journey.category != "local":return "ICF local: %s %s %s" % [s.rake, s.priority, s.journey]
	var capped := _service("C1", "lhb", calls.duplicate(true), {"speed_kmh": 300.0})
	made = Export.to_pack(capped, cat(), world(), false)
	if not made.ok or made.pack.services[0].speed_limit_kmh != 140.0:return "Speed cap above the stock: %s" % made.pack.services[0].get("speed_limit_kmh")
	if made.pack.services[0].name != "Ernakulam Junction - Thrissur":return "Default name: " + made.pack.services[0].name
	return true

func test_a_train_turns_round_where_it_cannot_run_on():
	# The Guruvayur branch faces Thrissur: from Shoranur a train turns round there.
	var calls := [Document.new_call("SRR", -1, 36000), Document.new_call("TCR", 38400, 39600), Document.new_call("GUV", 41400, -1)]
	var memu := _service("R1", "memu3", calls.duplicate(true))
	var made := Export.to_pack(memu, cat(), world(), true)
	if not made.ok:return "Export failed: %s %s" % [made.error, made.findings]
	var stops: Array = made.pack.services[0].stops
	if not stops[1].get("reverse", false) or stops[0].get("reverse", false) or stops[2].get("reverse", false):return "Reversal not booked at Thrissur: %s" % [stops]
	if not made.findings.any(func(f): return f.kind == "reverses" and f.call_index == 1):return "No finding for the reversal"
	if made.calls.R1 != [0, 1, 2]:return "Call map: %s" % [made.calls]
	# An engine and coaches need longer: it runs round its train.
	var short := _service("R2", "icf", [Document.new_call("SRR", -1, 36000), Document.new_call("TCR", 38400, 39000), Document.new_call("GUV", 41400, -1)])
	var refused := Export.to_pack(short, cat(), world(), false)
	if refused.ok or not refused.findings.any(func(f): return f.kind == "reverse_time"):return "A ten-minute run round was accepted: %s" % [refused.findings]
	return true

func test_export_writes_the_pack_and_says_how_to_play_it():
	var loaded := Document.load_file(SAMPLE)
	var path := "user://tt_builder_tests/exported.pack.json"
	var result := Export.export(loaded.doc, cat(), path)
	if not result.ok or not FileAccess.file_exists(path) or result.path != ProjectSettings.globalize_path(path):return "Export: %s" % result
	if not result.messages.any(func(m): return "F5" in m):return "No word on playing it: %s" % [result.messages]
	var broken := Document.new_document("Broken")
	broken.services.append(Document.new_service("B1", "", "memu3"))
	var refused := Export.export(broken, cat(), "user://tt_builder_tests/broken.pack.json")
	if refused.ok or refused.messages.is_empty():return "A broken document exported"
	if Export.default_pack_path(loaded.doc) != "user://tt_builder/exports/user_ernakulam_thrissur_sample.pack.json":return Export.default_pack_path(loaded.doc)
	return true

func test_prepare_arguments_are_the_shipped_day_settings():
	var args := Export.prepare_args("res://.local/x/pack.json", "res://.local/x", "S101")
	for want in ["--predictive", "--network", "--lively", "--native-core", "--delay-service=S101", Export.PREPARE]:
		if want not in args:return "Missing %s in %s" % [want, args]
	if "--snapshots" in args or "--snapshots" not in Export.prepare_args("a", "b", "S", true):return "Snapshots flag wrong"
	if Export.day_id("Ernakulam - Thrissur sample") != "user_ernakulam_thrissur_sample" or Export.day_id("") != "user_timetable":return "Day ids: " + Export.day_id("Ernakulam - Thrissur sample")
	return true
