extends SceneTree
## Whether the saves of game/autosave_capture.gd stay the simulation's own, byte for byte, over a long drive (docs/performance.md
## "The five-minute save"): the railway runs at the game's step, and every 20 to 30 s both captures are taken at the same step.
##   <godot> --headless --path . --script res://tools/soak_autosave_capture.gd -- --from=08:20 [--minutes=20] [--how=plain|chaos|custom|drive] [--service=K1] [--seed=1]
## chaos: with chaos on the way of --service. custom: a service of the player's own. drive: trains driven by hand, their doors opened,
## held and closed by hand (some too early) while passengers get on and off. In all of them the railway is saved, loaded and run on
## from the load every fifth capture, with the same keeper of copies. Copies are made ahead at any time, as in the game.
## Exit 0: no difference.
const Snapshot := preload("res://sim/world_snapshot.gd")
const Capture := preload("res://game/autosave_capture.gd")
const Trial := preload("res://tests/disruption_trial.gd")
const Passengers := preload("res://sim/passenger_service.gd")
var rng := RandomNumberGenerator.new()
var seen := {captures = 0, differ = 0, touched = 0, loads = 0, exchanging = 0, opened = 0, closed_early = 0, by_hand = 0, cabs = 0, held_looks = 0, events = 0, waiting_vb = 0}
var mine: Train = null
var opened_at := -1.0
var hold := 0.0
var calls := 0
var equipment = preload("res://game/cab_protection.gd").new() # the real brake and the warnings, as in the game

func _arg(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func _initialize() -> void: call_deferred("run")

func run() -> void:
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	rng.seed = int(_arg("seed", "1"))
	var how := _arg("how", "plain"); var from := _arg("from", "08:20"); var w: RailWorld
	if how == "custom":
		preload("res://game/custom/services.gd").file = "user://soak_custom.json"
		var minute := int(from.left(2)) * 60 + int(from.right(2))
		var made: Dictionary = preload("res://game/custom/start.gd").prepare({plan = {id = "MY001", name = "", rake = "memu3", type = "local", priority = 0, road = "", stops = [{code = "QLN", arr = minute, stand = 0}, {code = "TVC", arr = -1, stand = 0}]}}, preload("res://persistence/operating_days.gd").DAYS[0].id)
		if not made.ok: printerr("SOAK no custom service: ", made.reason); quit(2); return
		w = made.world
	else: w = Trial.day(from)
	if how == "chaos": preload("res://disruptions/control.gd").choose(w, {mode = "chaos", level = "full", service = _arg("service", "K1"), seed = rng.seed, weather = {}})
	var name := "%s %s" % [how, w.clock_text()]
	print("SOAK %s starts, %d trains" % [name, w.trains.size()])
	var keep := Capture.new(); var until := w.clock_seconds() + float(_arg("minutes", "20")) * 60.0
	var before = null; var before_text := ""
	# The very first capture right after the load, before a step.
	var due := w.clock_seconds()
	while true:
		if w.clock_seconds() >= due:
			var n: int = seen.captures; var session := {player = "x", n = n}
			var got: Dictionary = keep.capture(w, session); var full: Dictionary = Snapshot.capture(w, session)
			seen.captures += 1
			var a := var_to_bytes(got); var b := var_to_bytes(full)
			if a.is_empty() or b.is_empty(): printerr("SOAK nothing to compare"); quit(2); return
			if a != b:
				seen.differ += 1; print("SOAK %s DIFFERS at %s: %s" % [name, w.clock_text(), _where(got, full, "")])
			# The save before this one was being written while the railway ran on: it must be as it was.
			if before != null and _digest(before) != before_text: seen.touched += 1; print("SOAK %s: the save before %s changed afterwards" % [name, w.clock_text()])
			before = got; before_text = _digest(got)
			_count(w)
			if seen.captures % 5 == 0:
				var read = bytes_to_var(var_to_bytes(got))
				var loaded: Dictionary = Snapshot.restore(read)
				if not loaded.ok: seen.differ += 1; print("SOAK %s does not load at %s: %s" % [name, w.clock_text(), loaded.reason])
				else:
					w = loaded.world; seen.loads += 1; if mine != null: w.door_control_train = mine.id; mine = w.trains[mine.id]
					# Straight after the load.
					if var_to_bytes(keep.capture(w, session)) != var_to_bytes(Snapshot.capture(w, session)): seen.differ += 1; print("SOAK %s DIFFERS right after a load at %s" % [name, w.clock_text()])
			if w.clock_seconds() >= until: break
			due = w.clock_seconds() + rng.randf_range(20.0, 30.0)
		if how == "drive": _drive(w)
		w.step(1.0 / 30.0)
		if rng.randf() < .05: keep.warm(w, 500)
	print("SOAK %s to %s: %s" % [name, w.clock_text(), seen])
	quit(1 if seen.differ + seen.touched > 0 else 0)

static func _digest(value) -> String:
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(var_to_bytes(value)); return hash.finish().hex_encode()

func _count(w: RailWorld) -> void:
	for t: Train in w.trains.values():
		if not t.passengers.is_empty() and t.passengers.phase in Passengers.DOOR_PHASES: seen.exchanging += 1
		seen.cabs += int(not t.cab.is_empty()); seen.held_looks += int(not t.lookahead_cache.is_empty())
	seen.waiting_vb += w.dispatcher()._vb_yield.size()
	if w.disruptions != null: seen.events = maxi(seen.events, w.disruptions.runs.size())

## A stopping train is taken over, its doors worked by hand, and between the calls the player drives it for part of the way.
func _drive(w: RailWorld) -> void:
	w.cab = equipment
	if mine != null and (mine.lifecycle != "active" or mine.timetable == null or (calls >= 1 and mine.automatic and mine.speed > 5.0)): mine.automatic = true; mine = null; w.door_control_train = ""
	if mine == null:
		for t: Train in w.trains.values():
			if t.lifecycle == "active" and t.automatic and t.timetable != null and t.timetable.at_stop and not t.passengers.is_empty() and t.passengers.phase == "riding" and t.timetable.index < t.timetable.stops.size() - 1:
				mine = t; mine.automatic = false; mine.controller = -1.0; w.door_control_train = t.id; seen.by_hand += 1; opened_at = -1.0; calls = 0; return
		return
	var p := mine.passengers
	if p.phase in Passengers.DOOR_PHASES:
		if p.get("held", false) and opened_at >= 0.0 and w.clock_seconds() - opened_at > hold:
			if Passengers.close_doors(w, mine).ok: seen.closed_early += int(hold < 20.0); opened_at = -1.0
	elif mine.timetable.at_stop and mine.speed <= .001 and not mine.automatic:
		if p.get("served", -1) != mine.timetable.index and Passengers.open_reason(w, mine).is_empty():
			if Passengers.open_doors(w, mine).ok: opened_at = w.clock_seconds(); hold = rng.randf_range(4.0, 45.0); seen.opened += 1; calls += 1
		elif p.get("served", -1) == mine.timetable.index: mine.automatic = true
	elif mine.speed > 5.0 and rng.randf() < .001:
		# By hand for a while, then the computer again; it brings the train to its next call.
		mine.automatic = not mine.automatic
		mine.controller = 0.3 if not mine.automatic and rng.randf() < .5 else (-.3 if not mine.automatic else mine.controller)
	elif mine.automatic and mine.timetable.at_stop and mine.speed <= .001 and p.visit != mine.timetable.index: mine.automatic = false; mine.controller = -1.0

## The first place where two saves differ.
static func _where(a, b, path: String) -> String:
	if typeof(a) != typeof(b): return "%s: %s against %s" % [path, type_string(typeof(a)), type_string(typeof(b))]
	if a is Dictionary:
		if a.keys() != b.keys(): return "%s: keys %s against %s" % [path, a.keys(), b.keys()]
		for key in a:
			if var_to_bytes(a[key]) != var_to_bytes(b[key]): return _where(a[key], b[key], path + "/" + str(key))
	if a is Array:
		if a.size() != b.size(): return "%s: %d entries against %d" % [path, a.size(), b.size()]
		for i in a.size():
			if var_to_bytes(a[i]) != var_to_bytes(b[i]): return _where(a[i], b[i], "%s[%d]" % [path, i])
	return "%s: %s against %s" % [path, a, b]
