extends SceneTree
## How fast the checks are on this PC (docs/tt-builder-check.md, "Speed"):
## quick() on a document of N services booked at the minimum plus 12% (first
## call, then after one edit), and with --simulate the simulation of it.
##
## <godot> --headless --path . --script res://tools/tt_builder/check/bench.gd -- [--services=50] [--simulate] [--write=res://.local/ttbcheck/bench.ttb.json]
## (TRAIN_GAME_NATIVE_CORE=1)
const Checker := preload("res://tools/tt_builder/check/checker.gd")
const Network := preload("res://tools/tt_builder/check/network.gd")
const Document := preload("res://tools/tt_builder/core/document.gd")

## Services of the bench document, by stock and calls ("CODE~" passes).
const PATTERNS := [
	["memu3", ["ERS", "KUMM", "AROR", "EZP", "TUVR"]],
	["icf", ["ERS", "AROR", "SRTL", "ALLP"]],
	["lhb", ["TCR", "IJK~", "AWY", "ERN", "ERS"]],
	["memu3", ["KTYM", "ETM", "PVRD", "TRTR", "ERS"]],
	["vb16", ["ERS", "TCR", "SRR"]],
	["memu3", ["SRR", "OTP", "PGT"]],
	["demu", ["SRR", "VDKS", "KZC", "AAM", "NIL"]],
	["icf", ["QLN", "KYJ", "HAD", "ALLP"]],
	["lhb_wap5", ["TVC", "QLN~", "KYJ", "ALLP", "ERS"]],
	["memu3", ["TCR", "AMLR", "GUV"]],
]

func _initialize() -> void:call_deferred("run")

## A document of n services, the patterns in turn, a quarter of an hour apart.
static func bench_doc(n: int) -> Dictionary:
	var services := []
	for i in n:
		var p: Array = PATTERNS[i % PATTERNS.size()]
		services.append(booked("S%03d" % i, p[0], p[1], 18000 + i * 900))
	var d := Document.new_document("Bench %d" % n)
	d.services = services
	return d

static func booked(id: String, stock: String, codes: Array, dep: int) -> Dictionary:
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
		t += int(ceilf(r.seconds * 1.12 / 60.0) * 60.0)
		if passing:s.calls.append(Document.new_call(code, -1, t, "", true))
		elif i == codes.size() - 1:s.calls.append(Document.new_call(code, t, -1))
		else:
			s.calls.append(Document.new_call(code, t, t + 120))
			t += 120
		previous_stop = not passing
	return s

func run() -> void:
	var n := 50
	var simulate := false
	var write := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--services="):n = int(arg.trim_prefix("--services="))
		if arg == "--simulate":simulate = true
		if arg.begins_with("--write="):write = arg.trim_prefix("--write=")
	var began := Time.get_ticks_usec()
	Network.model(true)
	print("railway model: %.0f ms (built: %s)" % [(Time.get_ticks_usec() - began) / 1000.0, Network.last_build_seconds > 0.0])
	var doc := bench_doc(n)
	if not write.is_empty():Document.save_file(doc, write)
	# The runs minimum_run() made while booking are not quick()'s: this is cold.
	var times := []
	for turn in 3:
		var t0 := Time.get_ticks_usec()
		var findings := Checker.quick(doc)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		if turn == 0:print("findings: %d (%d errors)" % [findings.size(), findings.filter(func(f): return f.severity == "error").size()])
		# An edit between rounds: one service a minute later.
		for c: Dictionary in doc.services[turn].calls:
			if int(c.arr) >= 0:c.arr = int(c.arr) + 60
			if int(c.dep) >= 0:c.dep = int(c.dep) + 60
	print("quick(): %d services: first call %.0f ms, after an edit %.0f ms, %.0f ms" % [n, times[0], times[1], times[2]])
	if simulate:
		var t0 := Time.get_ticks_msec()
		var result := Checker.simulate(doc, null, func(p: Dictionary): return true)
		var span := 0.0
		for s: Dictionary in result.get("services", []):
			for c: Dictionary in s.calls:span = maxf(span, float(c.sim_arr))
		print("simulate(): %d services: ok=%s %.1f s wall (child %.1f s), sim span to %s, %d findings, error '%s'" % [n, result.ok, (Time.get_ticks_msec() - t0) * .001,
			float(result.get("wall_seconds", 0.0)), preload("res://sim/world_clock.gd").format_time(span), result.get("findings", []).size(), result.get("error", "")])
		var late := []
		for s: Dictionary in result.get("services", []):
			for c: Dictionary in s.calls:
				if c.late_s > 120.0:late.append("%s %s %+.0f s" % [s.id, c.station, c.late_s])
		print("late over 2 min: %d %s" % [late.size(), late.slice(0, 10)])
	quit(0)
