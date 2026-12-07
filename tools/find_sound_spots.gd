extends SceneTree
## Where and when to hear the detail sounds of 7 December 2026 (docs/train-sounds.md) on the
## shipped day, for dev-launcher commands (docs/dev-launcher.md): loads Explore by time's
## five-minute state at --from and runs the railway on under the AI, as the dev launcher
## does, to --to, watching every passenger service:
##   stop      a train coming to a stand at a station (brake squeal; ICF / LHB / VB)
##   points    a train's head on the diverging road of points at 15-45 km/h
##   crossover the same on a crossover between two lines
##   flat      a rake with a flat wheel (train_detail_sound.gd) running at 55-65 km/h
##   start     a train pulling away (buffer knocks running out; ICF)
##   <godot> --headless --path . --script res://tools/find_sound_spots.gd -- [--from=07:30 --to=08:30]
## Prints, per kind, the first few with the time a minute before (for --dev-time) and writes
## them all to --out (JSON). Read-only: nothing is saved.
const Times := preload("res://persistence/railway_times.gd")
const Starts := preload("res://persistence/service_starts.gd")
const DevLaunch := preload("res://game/dev_launch.gd")
const Contacts := preload("res://game/track_contacts.gd")
const Detail := preload("res://game/train_detail_sound.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var from := DevLaunch.parse_time("07:30")
	var to := DevLaunch.parse_time("08:30")
	var out := "res://.local/sound-spots.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): from = DevLaunch.parse_time(arg.get_slice("=", 1))
		if arg.begins_with("--to="): to = DevLaunch.parse_time(arg.get_slice("=", 1))
		if arg.begins_with("--out="): out = arg.get_slice("=", 1)
	var stock := {}
	var starts := Starts.catalogue()
	if starts.ok:
		for row: Dictionary in starts.data.services: stock[str(row.id)] = str(row.stock)
	var times := Times.catalogue()
	if not times.ok: printerr("no catalogue: ", times.reason); quit(1); return
	var states: Array = times.data.states
	var state: Dictionary = states[clampi(floori((from - float(states[0].clock)) / 300.0), 0, states.size() - 1)]
	var loaded := Times.load_state(state)
	if not loaded.ok: printerr(loaded.reason); quit(1); return
	var w: RailWorld = loaded.world
	var layout := Contacts.new(w.graph)
	# The diverging roads of points (track_contacts.gd `diverging`, else the reverse road)
	# and which of them are crossovers (short, a switch at each end).
	var roads := {}
	for eid: String in layout.junctions:
		for j: Dictionary in layout.junctions[eid]:
			if not bool(j.get("diverging", not j.primary)) or j.frog < 0: continue
			var e: Dictionary = w.graph.edges[eid]
			var crossover: bool = e.length < 250.0 and w.graph.switches.has(e.a) and w.graph.switches.has(e.b)
			if not roads.has(eid): roads[eid] = []
			roads[eid].append({node = j.node, from_a = e.a == j.node, toe = float(j.toe), end = float(j.end), crossover = crossover, length = float(e.length)})
	var found := {stop = [], points = [], crossover = [], flat = [], start = []}
	var seen := {}
	var last_speed := {}
	var stood := {}
	var flats := {}
	var began := Time.get_ticks_msec()
	while w.clock_seconds() < to:
		w.step(.25)
		var clock := w.clock_seconds()
		if clock < from: continue
		for t: Train in Times.available(w):
			if t.path.is_empty(): continue
			var kind: String = stock.get(t.id, str(t.stock_kind).trim_prefix("ported:"))
			var kmh := t.speed * 3.6
			var before: float = last_speed.get(t.id, kmh)
			last_speed[t.id] = kmh
			var where := _near(w, t)
			# A stand at a station, and its start away again.
			if kmh == 0.0 and before > 0.0 and t.timetable != null and t.timetable.at_stop:
				if not seen.has("stop/" + t.id + where):
					seen["stop/" + t.id + where] = true
					found.stop.append({service = t.id, stock = kind, clock = clock, station = where})
				stood[t.id] = clock
			if kmh > 0.0 and before == 0.0 and stood.has(t.id) and clock - float(stood[t.id]) > 20.0:
				if not seen.has("start/" + t.id + where):
					seen["start/" + t.id + where] = true
					found.start.append({service = t.id, stock = kind, clock = clock, station = where})
				stood.erase(t.id)
			# The head on the diverging road of points.
			var edge: String = t.path[0].edge
			if roads.has(edge) and kmh >= 15.0 and kmh <= 45.0:
				for j: Dictionary in roads[edge]:
					var d: float = t.head_s if j.from_a else j.length - t.head_s
					if d < j.toe or d > j.end: continue
					var key := "%s/%s/%s" % ["crossover" if j.crossover else "points", t.id, j.node]
					if seen.has(key): continue
					seen[key] = true
					found["crossover" if j.crossover else "points"].append({service = t.id, stock = kind, clock = clock, kmh = snappedf(kmh, .1), node = j.node, station = where})
			# A rake with a flat wheel at 55-65 km/h.
			if not flats.has(t.id):
				var cars := []
				var choice := kind
				if choice in Stock.CHOICES:
					var formation := Stock.formation(choice, t.rake_profile if t.rake_profile in Stock.profiles(choice) else "")
					for i in formation.size():
						if not Detail.flats(t.id, i, str(formation[i].model)).is_empty(): cars.append(i)
				flats[t.id] = cars
			if not flats[t.id].is_empty() and kmh >= 55.0 and kmh <= 65.0 and not seen.has("flat/" + t.id):
				seen["flat/" + t.id] = true
				found.flat.append({service = t.id, stock = kind, clock = clock, kmh = snappedf(kmh, .1), cars = flats[t.id], station = where})
	print("SPOTS ran %s to %s in %.0f s" % [DevLaunch.time_text(from), DevLaunch.time_text(to), (Time.get_ticks_msec() - began) * .001])
	for kind in found:
		print("SPOTS %s: %d" % [kind, found[kind].size()])
		for row: Dictionary in found[kind].slice(0, 12):
			print("  %s (a minute before: %s)  %-5s %-10s %s %s" % [DevLaunch.time_text(row.clock), DevLaunch.time_text(row.clock - 60.0), row.service, row.stock, row.station,
				("%.0f km/h" % row.kmh) if row.has("kmh") else "", ])
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(found, " ")); f.close()
	quit(0)

## The nearest station to the train's head, by name.
func _near(w: RailWorld, t: Train) -> String:
	var p: Vector3 = w.graph.position(t.path[0].edge, t.head_s)
	var best := ""; var most := INF
	for st: Dictionary in w.stations:
		var at = st.get("origin")
		if not (at is Vector3): continue
		var d := Vector2(p.x - at.x, p.z - at.z).length()
		if d < most: most = d; best = str(st.name)
	return best
