extends "res://tools/chennai_emu_trial.gd"
## What the second list of close tracks (sim/track_fouling.gd `wide`) costs a step: the trial's traffic runs until enough EMUs are
## under way, and from that very state the railway goes on with the list for all trains alone and with both, in turn.
##   <godot> --headless --path . --script res://tools/wide_trains_cost.gd -- --hour=peak --hours=2 --more=2 --forms=emu [--emus=50] [--seconds=120] [--rounds=4]
const Snapshot := preload("res://sim/world_snapshot.gd")

func emus(world: RailWorld) -> int: return world.active_trains().filter(func(t): return t.stock_kind == "ported:emu_chn").size()

func link() -> int:
	var linked := super(); var want := int(option("emus", "50"))
	while w.time < 4.0 * 3600.0 and emus(w) < want: w.step(.1)
	print("COST from %s: %d trains, %d EMUs, %d of them moving" % [w.clock_text(), w.active_trains().size(), emus(w), w.active_trains().filter(func(t): return t.stock_kind == "ported:emu_chn" and t.speed > .1).size()])
	var state: Dictionary = Snapshot.capture(w); var all := {today = [], both = []}; var ends := {}
	Line.on()
	for round in int(option("rounds", "4")):
		for which: String in (["today", "both"] if round % 2 == 0 else ["both", "today"]):
			var restored: Dictionary = Snapshot.restore(state.duplicate(true))
			if not restored.ok: print("not restored: ", restored.reason); quit(1); made.clear(); groups.clear(); return linked
			var v: RailWorld = restored.world
			v.set_fouls(Close.of(v.graph) if which == "today" else Close.both(v.graph))
			v.simulation_workers = 0; v.dispatcher().predictive.asynchronous = false
			for i in 300: v.step(1.0 / 30.0)
			var took := []
			for i in int(float(option("seconds", "120")) * 30.0):
				var t := Time.get_ticks_usec(); v.step(1.0 / 30.0); took.append((Time.get_ticks_usec() - t) * .001)
			took.sort(); all[which].append([took.reduce(func(sum, x): return sum + x, 0.0) / took.size(), took[took.size() / 2], took[took.size() * 99 / 100]])
			ends[which] = [v.active_trains().size(), emus(v)]
	for which: String in all:
		var runs: Array = all[which]
		print("COST %-6s ms a step, middle of %d runs: mean %.3f, half under %.3f, 99 of 100 under %.2f; each mean %s; trains and EMUs at the end %s" % [which, runs.size(), _middle(runs, 0), _middle(runs, 1), _middle(runs, 2), runs.map(func(r): return snappedf(r[0], .001)), ends[which]])
	Line.off(); made.clear(); groups.clear()
	return linked

static func _middle(runs: Array, k: int) -> float:
	var x := runs.map(func(r): return r[k]); x.sort()
	return (x[x.size() / 2] + x[(x.size() - 1) / 2]) * .5
