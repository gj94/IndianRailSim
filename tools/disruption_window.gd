extends SceneTree
## A window of the shipped day with a disruption on it, from a recorded five-minute state:
## did it end, did every train get on its way, was it safe (tests/disruption_trial.gd)?
##   <godot> --headless --path . --script res://tools/disruption_window.gd --
##     --clock=08:00 --minutes=60 [--mode=one --kind=signal_held | --mode=few | --mode=bad]
##     [--seed=1] [--after=60] [--for=15] [--train=K1] [--place='{"signal_id":"X"}']
##     [--kinds=a,b] [--patience=20] [--twice] [--script-check]
## --mode=none runs the same window without: for the lateness and the trains that stand anyway.
## --twice runs it again with a save in the middle and wants the same state to the last bit.
## --script-check also asks the script for every answer of the native core (slow) and counts
## the differences. Prints the notices, the trains that stand and what each waits for, and one
## line `WINDOW {json}`; exits 1 when something is wrong. A minute to load, then about 4 to 6 s a
## simulated minute.
const Trial := preload("res://tests/disruption_trial.gd")

func _initialize() -> void: call_deferred("run")

func _argument(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var given := OS.get_cmdline_user_args()
	if "--script-check" in given: RailWorld.verify_native = true
	var options := {mode = _argument("mode", "none" if _argument("kind").is_empty() else "one"), kind = _argument("kind"), seed = int(_argument("seed", "1")),
		after = float(_argument("after", "60")), minutes = float(_argument("for", "0")), train = _argument("train"), kinds = Array(_argument("kinds").split(",", false))}
	if not _argument("place").is_empty(): options.place = JSON.parse_string(_argument("place"))
	var how := {minutes = float(_argument("minutes", "60")), patience = float(_argument("patience", "20")), print = true}
	var clock := _argument("clock", "08:00")
	var began := Time.get_ticks_msec()
	var w := Trial.day(clock)
	print("loaded in %d s" % ((Time.get_ticks_msec() - began) / 1000))
	began = Time.get_ticks_msec()
	var report := Trial.run(w, options, how)
	var seconds := (Time.get_ticks_msec() - began) / 1000.0
	for row: Dictionary in report.notices: print("  %s  %s: %s" % [preload("res://sim/world_clock.gd").format_time(row.clock), "/".join(row.to), row.text])
	for row: Dictionary in report.over: print("OVER ", row)
	var same := "not asked"
	if "--twice" in given:
		how.save_at = how.minutes / 2.0
		var again := Trial.run(Trial.day(clock), options, how)
		same = "yes" if again.hash == report.hash else "NO"
	if not report.ok: print("WRONG\n", report.text)
	else: print("Every train is on its way.")
	print("WINDOW ", JSON.stringify({clock = clock, minutes = how.minutes, mode = options.mode, kind = options.kind, ok = report.ok, hash = report.hash.left(16), same_after_save = same,
		late_min = snappedf(report.late, .1), stuck = report.stuck.map(func(r): return r.train), unsafe = report.unsafe.size(), notices = report.notices.size(),
		native_mismatches = RailWorld.native_mismatches, run_s = seconds}))
	quit(0 if report.ok and same != "NO" and RailWorld.native_mismatches == 0 else 1)
