extends SceneTree
## How closely EMUs can follow one another (docs/chennai/engine.md, "Headway"): on the made-up suburban
## line of tools/suburban_load.gd alone, trains leave one end every --every seconds, call everywhere, and
## turn round at the other end into the same service back.
##   <godot> --headless --path . --script res://tools/headway_trial.gd -- --work=<folder> [--every=180,150,120] [--block=450]
##     [--trains=12] [--turn=8] [--dwell=0.5]
const Load := preload("res://tools/suburban_load.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Turnround := preload("res://sim/turnround.gd")
const Clock := preload("res://sim/world_clock.gd")

func _initialize() -> void: call_deferred("run")
func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	for block in option("block", "450").split(","):
		var path := option("work").path_join("headway_%s.json" % block)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(Load.line(0, 430000.0, -250000.0, float(block)))); file.close()
		Kerala.todays_railway(true)
		Kerala.test_lines = [path]
		for every in option("every", "180,150,120").split(","): once(float(block), float(every))
	quit()

func once(block: float, every: float) -> void:
	var w := Kerala.build(true)
	w.simulation_workers = 0
	w.dispatcher().predictive.asynchronous = false
	w.clock_start = 36000.0
	w.dispatcher().enabled = true
	var names := Load.codes(0).slice(0, 11) # 19 km, points at both ends
	var there: Array = names.map(func(c): return [c, 1]); var back: Array = names.map(func(c): return [c, -1]); back.reverse()
	var out := []; var home := []
	for i in int(option("trains", "12")):
		var leaves := 36300.0 + i * every
		there[0] = [names[0], 1, "", [1 + i % 4]] # (from all four platforms in turn)
		var a := Services.service(w, "A%02d" % i, "emu", there, Clock.format_time(leaves), 45.0, true)
		_dwell(a)
		var turns: float = a.timetable.planned_arrival(10) + float(option("turn", "8")) * 60.0
		var b := Services.service(w, "B%02d" % i, "emu", back, Clock.format_time(turns), 45.0, true)
		_dwell(b)
		var no := Turnround.link(w, a, b, minf(5.0, float(option("turn", "8"))))
		if no != "": printerr(no)
		out.append(a); home.append(b)
	var seen := 0; var unsafe := 0
	while w.time < 4.0 * 3600.0 and home.any(func(t): return not t.service_complete):
		w.step(.1)
		for e in w.events:
			if e.seq > seen and e.kind in ["spad", "safety", "warning"]: unsafe += 1
		seen = w._event_seq
		# (Home again a rake is taken off the railway: this line has no depot.)
		for t in home:
			if t.service_complete and t.lifecycle == "active" and t.speed < .01 and w.time - (t.completed_timetable if t.completed_timetable != null else t.timetable).actual_arrivals[-1] + w.clock_start > 60.0: t.lifecycle = "stored"
	for trains in [out, home]:
		var gaps := []
		for stop in 11:
			var times := []
			for t: Train in trains:
				var tt = t.timetable if t.completed_timetable == null else t.completed_timetable
				var at: float = tt.actual_departures[stop] if stop < 10 else tt.actual_arrivals[stop]
				if at >= 0: times.append(at)
			var between := []
			for i in range(1, times.size()): between.append(times[i] - times[i - 1])
			between.sort()
			gaps.append("-" if between.is_empty() else "%.0f/%.0f" % [between[0], between[between.size() / 2]])
		print("   seconds between trains leaving each station, least/middle: ", " ".join(gaps))
	print("HEADWAY block %d every %d s: out %s | back %s | unsafe %d, not home %d" % [block, every, _told(out), _told(home), unsafe, home.filter(func(t): return not t.service_complete).size()])

func _dwell(t: Train) -> void:
	for i in range(1, t.timetable.stops.size() - 1): t.timetable.stops[i].dwell_minutes = float(option("dwell", "0.5"))

## First and last train: minutes for the way, how late it left; and the least and mean interval at the end.
func _told(trains: Array) -> String:
	var ways := []; var ends := []; var late := 0.0
	for t: Train in trains:
		var tt = t.timetable if t.completed_timetable == null else t.completed_timetable
		if tt.actual_arrivals[-1] < 0: continue
		ways.append((tt.actual_arrivals[-1] - tt.actual_departures[0]) / 60.0); ends.append(tt.actual_arrivals[-1])
		late = maxf(late, tt.actual_departures[0] - tt.departure)
	if ways.is_empty(): return "none arrived"
	ends.sort()
	return "%d trains, way %.1f to %.1f min, left up to %.0f s late, came in every %.0f s" % [ways.size(), ways.min(), ways.max(), late, (ends[-1] - ends[0]) / maxf(1, ends.size() - 1)]
