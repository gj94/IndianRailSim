extends "res://tools/whole_map/day_run.gd"
## How long a rake keeps its platform after its journey has ended: until it is off to a depot road, by station,
## direction and kind of rake (docs/whole-map/planner.md). The whole-map planner books by it (settings.mjs `ended`).
##   <godot> --headless --path . --script res://tools/measure_platform_stays.gd -- --plan-file=<the planner's pack>
##       --pack=<file for the cut pack> --output=<folder> [--calls=4]
## Every train of the plan that ends on the map runs its last few calls only, all at their booked times. Trains that
## start are left out, so what is measured is the rake's own time, without the rule that sends it off early for one.
var stays := {}
var plan_file := ""
var calls := 4

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plan-file="): plan_file = arg.trim_prefix("--plan-file=")
		elif arg.begins_with("--pack="): pack_path = arg.trim_prefix("--pack=")
		elif arg.begins_with("--calls="): calls = int(arg.trim_prefix("--calls="))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plan_file))
	var w: RailWorld = Pack.blank("kerala_coast", true)
	var depots := {}
	for road: String in w.depots: depots[str(w.depots[road].station)] = true
	# Where a cut journey may begin: a station with signals and room, and without a depot, so that it does not fill one.
	var begins := {}
	for st: Dictionary in w.stations:
		if st.platform_tracks.size() > 2 and not st.get("through_halt", false) and not depots.has(str(st.code)): begins[str(st.code)] = true
	data.services = data.services.filter(func(s): return not s.stops[-1].has("boundary"))
	var cut := []
	for s: Dictionary in data.services:
		var at: int = maxi(0, s.stops.size() - calls)
		while at > 0 and not begins.has(str(s.stops[at].block).get_slice("_P", 0)): at -= 1
		if s.stops[at].has("boundary"): at += 1
		var clock: PackedStringArray = str(s.departure).split(":")
		var began: float = float(clock[0]) * 60.0 + float(clock[1]) + (float(clock[2]) / 60.0 if clock.size() > 2 else 0.0)
		var first: float = float(s.stops[at].minutes_from_origin)
		var leaves: float = began + first
		if leaves >= 1440.0: continue # its last part begins after midnight: too late for this day
		s.departure = "%02d:%02d" % [floori(fmod(leaves, 1440.0) / 60.0), floori(fmod(leaves, 60.0))]
		s.stops = s.stops.slice(at)
		for stop: Dictionary in s.stops: stop.minutes_from_origin = float(stop.minutes_from_origin) - first
		s.stops[0].dwell_minutes = 0.0
		for stop: Dictionary in s.stops: stop.erase("passers"); stop.erase("booked_wait_minutes")
		cut.append(s)
	data.services = cut
	data.name = "Ends of journeys"
	var built: Dictionary = Pack.build(data, "kerala_coast")
	if not built.ok: printerr("REFUSED " + str(built.reason)); quit(1); return
	FileAccess.open(pack_path, FileAccess.WRITE).store_string(JSON.stringify(data))
	print("CUT %d services" % data.services.size())
	await super.run()
	var rows := {}
	for id: String in stays:
		var o: Dictionary = stays[id]
		if not o.has("off"): continue
		var key := "%s %s %s" % [o.at, "D" if o.dir > 0 else "U", o.kind]
		if not rows.has(key): rows[key] = []
		rows[key].append([snappedf((o.off - o.from) / 60.0, .1), id, o.phase])
	var keys := rows.keys(); keys.sort()
	for key: String in keys:
		rows[key].sort_custom(func(a, b): return a[0] < b[0])
		var r: Array = rows[key]
		print("STAY %s: %d, median %.1f, longest %.1f (%s, %s)" % [key, r.size(), r[r.size() / 2][0], r[-1][0], r[-1][1], r[-1][2]])
	FileAccess.open(output + "/stays.json", FileAccess.WRITE).store_string(JSON.stringify(stays))

func observe_starts_and_shunts(w) -> void:
	super.observe_starts_and_shunts(w)
	for t: Train in w.trains.values():
		if not t.service_complete and not stays.has(t.id): continue
		var o: Dictionary = stays.get(t.id, {})
		if o.has("off"): continue
		if o.is_empty():
			var road: String = t.path[0].edge
			o = {at = road.get_slice("_P", 0), road = road, dir = int(t.path[0].dir), from = w.clock_seconds(), kind = "unit" if preload("res://sim/reversal.gd").default_minutes(t) < 10 else "loco", phase = ""}
			stays[t.id] = o
		var here: bool = t.lifecycle == "active" and (t.path.any(func(p): return p.edge == o.road))
		if here and t.depot.get("phase", "") != o.phase: o.phase = str(t.depot.get("phase", ""))
		if not here: o.off = w.clock_seconds()
