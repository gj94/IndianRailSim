extends SceneTree
## Which train and which question made a spell of dear steps: the day is gone through again from its own last saved state
## before the spell, so nothing of this touches the day itself. tools/whole_map/day_facts.py finds the spells and reads
## what is written here (<run folder>/dear.json).
##   <godot> --headless --path . --script res://tools/whole_map/probes/dear_steps.gd -- <run folder> <from>-<to> [..]  [--dear=500]
## from and to in seconds of the day. Dear: a step of 2 s over so many ms by the clock.
## The questions at a train's start are asked again one by one, once a minute of a spell; of others only the part is told.
## On another version of the dispatcher than the day's own the trains may go a little otherwise.
const Prepared := preload("res://persistence/prepared_state.gd")
const Starts := preload("res://sim/depot_starts.gd")
const Life := preload("res://sim/service_lifecycle.gd")
var dear := 500.0

func ms(from: int) -> float: return (Time.get_ticks_usec() - from) / 1000.0

func _initialize() -> void:
	var folder := ""; var spells := []
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--dear="): dear = float(x.trim_prefix("--dear="))
		elif folder.is_empty(): folder = x
		else: spells.append([int(x.get_slice("-", 0)), int(x.get_slice("-", 1))])
	spells.sort()
	var states := []
	for f in DirAccess.get_files_at(folder + "/at"):
		if f.ends_with(".bin"): states.append(int(f.trim_prefix("T").trim_suffix(".bin")))
	states.sort()
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var out := []; var w: RailWorld = null; var trial = null
	for spell: Array in spells:
		var before: Array = states.filter(func(s): return s <= spell[0])
		if before.is_empty(): print("No state before %d" % spell[0]); continue
		if w == null or w.clock_seconds() > spell[0] or w.clock_seconds() < before[-1]:
			w = preload("res://sim/world_snapshot.gd").restore(Prepared.read(folder + "/at/T%06d.bin" % before[-1]).data).world
			w.dispatcher().predictive.asynchronous = false
			w.dispatcher().predictive.offline_workers = 4
			trial = preload("res://sim/service_trial.gd").new(w)
		while w.clock_seconds() < spell[0]: trial.step()
		out.append(look(w, trial, spell))
		print("SPELL " + JSON.stringify(out[-1]))
		var f := FileAccess.open(folder + "/dear.json", FileAccess.WRITE); f.store_string(JSON.stringify(out, " ")); f.close()
	quit()

func look(w: RailWorld, trial, spell: Array) -> Dictionary:
	var steps := 0; var first := -1.0; var last := -1.0; var spent := 0.0; var most := 0.0; var others := []
	var parts := {}; var who := {}; var asked_at := -INF
	w.profile_enabled = true
	while w.clock_seconds() < spell[1]:
		w.profile_usec.clear()
		var a := Time.get_ticks_usec(); trial.step(); var took := ms(a)
		if took < dear: others.append(took); continue
		steps += 1; spent += took; most = maxf(most, took); last = w.clock_seconds()
		if first < 0: first = last
		# The dearest part, and within the dispatcher the dearest there (its parts are counted in it).
		var top := ""; var entry: float = w.profile_usec.get("service_entry", 0) / 1000.0
		if entry > took / 2: top = "service_entry"
		else:
			for k: String in w.profile_usec:
				if k != "dispatch_and_signals" and (top.is_empty() or w.profile_usec[k] > w.profile_usec[top]): top = k
		if not parts.has(top): parts[top] = [0, 0.0]
		parts[top][0] += 1; parts[top][1] += w.profile_usec.get(top, 0) / 1000.0
		if top == "service_entry" and w.clock_seconds() - asked_at >= 60.0:
			asked_at = w.clock_seconds(); ask(w, who)
	w.profile_enabled = false
	others.sort()
	return {from = spell[0], to = spell[1], dear = steps, first = first, last = last, seconds = snappedf(spent / 1000, .1), most_ms = roundi(most),
		usual_ms = roundi(others[others.size() / 2]) if others.size() >= 10 else -1, parts = parts, starts = who}

func ask(w: RailWorld, who: Dictionary) -> void:
	w._cache_occupancy = false; w._native_live = false
	for t: Train in w.trains.values():
		if t.lifecycle != "scheduled" or w.clock_seconds() < t.timetable.departure - Starts.SINGLE_LINE_EARLY_LEAD: continue
		var a := Time.get_ticks_usec(); var kind := "a start out of the depot"
		var yes: bool = Starts.try_start(w, t, {}); var took := ms(a)
		if not yes and w.clock_seconds() >= t.timetable.departure - Life.PREPARATION and Life.can_enter(w, t, {}):
			a = Time.get_ticks_usec()
			w.dispatcher()._planner.way_out.shut_in(w, w.dispatcher()._planner, t)
			if ms(a) > took: took = ms(a); kind = "a start in place"
		if took < 20.0: continue
		if not who.has(t.id): who[t.id] = {road = t.path[0].edge, departure = t.timetable.departure, asked = 0, most_ms = 0, refused = 0, kind = kind}
		who[t.id].asked += 1; who[t.id].most_ms = maxi(who[t.id].most_ms, roundi(took)); who[t.id].refused += int(not yes)
