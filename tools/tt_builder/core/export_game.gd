extends RefCounted
## From a timetable builder document to what the game plays (docs/tt-builder.md,
## "Playing it in the game").
##
## to_pack(): the document as the game's portable service pack (format
## "train-game-services", sim/service_pack.gd). The service designer (F5, Import)
## plays that file as it is, and it is the input of the game's own day preparation.
## export(): to_pack() written to a file, with messages for the app.
## prepare(): the game's day preparation (tools/prepare_timetable_variant.gd) run on
## a pack, in another Godot process. install(): a prepared folder as a user
## timetable, which the game lists through the hook in persistence/operating_days.gd.
##
## The simulation's scripts are loaded only when they are needed (loading this file
## costs no more than the document's), and the railway is built once and kept
## (world()); pass another world to use that. Nothing here changes the game's files.

const Document := preload("res://tools/tt_builder/core/document.gd")
const BUILDER := "res://tools/tt_builder/core/catalogue_build.gd"
const PACK := "res://sim/service_pack.gd"
const STOCK := "res://sim/stock/ported_stock.gd"
const BERTH := "res://sim/berth_clearance.gd"
const CLOCK := "res://sim/world_clock.gd"
const TRAIN := "res://sim/train.gd"
const REVERSAL := "res://sim/reversal.gd"
const DEPOTS := "res://sim/depot_workings.gd"

## Service classes: the dispatcher's priority (sim/precedence.gd tiers), the game's
## journey category, the speed cap the shipped day books (kerala_overtakes.gd).
const PRIORITY := {local = 30, mail = 55, superfast = 75, vande_bharat = 95}
const CATEGORY := {local = "local", mail = "mail", superfast = "superfast", vande_bharat = "vb"}
const SPEED_KMH := {local = 110.0, mail = 110.0, superfast = 110.0, vande_bharat = 130.0}
## The world starts this long before the first departure, on a five-minute mark, so
## that the first rakes come out of their depots in time.
const LEAD_S := 3600
const USER_ROOT := "user://timetables"
const EXPORTS := "user://tt_builder/exports"
const PREPARE := "res://tools/prepare_timetable_variant.gd"
## A search between two stops gives up this far beyond the catalogue's way.
const SEARCH_MARGIN_M := 20000.0
## Turning round at a call costs this much in the choice of roads (metres), so a
## train turns round only where it cannot run on.
const REVERSE_COST := 100000.0
## The distance over the track between two calls' roads, per metre, in that choice:
## a tie-break (a kilometre weighs as much as one road number).
const DISTANCE_WEIGHT := .001

static var _world = null
static var _world_lock := Mutex.new()

## The shipped railway, built on first use and kept (catalogue_build.gd shipped_world()).
static func world():
	_world_lock.lock()
	if _world == null:_world = load(BUILDER).shipped_world()
	var w = _world
	_world_lock.unlock()
	return w

## The railway's signature in a pack (sim/service_pack.gd signature(), about 2 s),
## kept for each world it was taken of.
static var _signatures := {}
static func signature(w) -> String:
	var id: int = w.get_instance_id()
	var kept: Array = _signatures.get(id, [])
	if kept.is_empty() or kept[0].get_ref() != w:
		kept = [weakref(w), load(PACK).signature(w)]
		_signatures[id] = kept
	return kept[1]

## The service's class: its own `class`, else local for a passenger rake, else the stock's.
static func service_class(service: Dictionary, cat) -> String:
	var klass := str(service.get("class", ""))
	if PRIORITY.has(klass):return klass
	if str(service.get("rake", "")) == "passenger":return "local"
	var stock: Dictionary = cat.stock(str(service.get("stock", "")))
	return str(stock.get("class", "mail"))

## The service's rake: its own `rake`, else the passenger rake for a local where the
## stock has one, else the stock's first.
static func service_rake(service: Dictionary, cat) -> String:
	var stock: Dictionary = cat.stock(str(service.get("stock", "")))
	var rakes: Array = stock.get("rakes", []).map(func(r): return str(r.id))
	var rake := str(service.get("rake", ""))
	if rake in rakes:return rake
	if service_class(service, cat) == "local" and "passenger" in rakes:return "passenger"
	return rakes[0] if not rakes.is_empty() else ""

## The game's train for a service (its stock, rake and performance).
static func train_for(service: Dictionary, cat):
	var t = load(TRAIN).new(str(service.get("id", "X")), 1)
	load(STOCK).configure(t, str(service.get("stock", "")), service_rake(service, cat))
	return t

## {ok, pack, findings, error, calls, start}. The document as a "train-game-services"
## pack for the shipped railway (boundary network, Predictive V2 dispatcher).
## Findings as Document.validate() gives them, and the export's own; an error among
## them means no pack. `calls`: {service id: [the stop each call became, -1 for a
## pass]}; `start`: the world's start (seconds). `verify` also runs the game's own
## check of the pack (sim/service_pack.gd build(), which builds the railway again).
static func to_pack(doc: Dictionary, cat, w = null, verify: bool = true) -> Dictionary:
	var findings := Document.validate(doc, cat)
	var fail := func(error: String): return {ok = false, pack = {}, findings = findings, error = error, calls = {}, start = 0}
	var errors := Document.errors(findings).size()
	if errors > 0:return fail.call("The timetable has %d error%s; put them right first" % [errors, "" if errors == 1 else "s"])
	if doc.services.is_empty():return fail.call("The timetable has no services")
	if w == null:w = world()
	var by_code := {}
	for st: Dictionary in w.stations:by_code[st.code] = st
	var services := []
	var calls := {}
	var first := Document.DAY
	for k in doc.services.size():
		var made := _service(doc.services[k], k, cat, w, by_code)
		findings.append_array(made.findings)
		if made.ok:
			services.append(made.data)
			calls[made.data.id] = made.calls
			first = mini(first, int(doc.services[k].calls[0].dep))
	var missing: int = doc.services.size() - services.size()
	if missing > 0:return fail.call("%d service%s cannot be made for the game" % [missing, "" if missing == 1 else "s"])
	var start := maxi(0, (first - LEAD_S) / 300 * 300)
	var name := str(doc.get("name", "")).strip_edges()
	var Pack = load(PACK)
	if name.is_empty() or not Pack._text(name, 100):name = "My timetable"
	var pack := {format = "train-game-services", version = 1, layout = "kerala_coast", boundary_network = true, dispatcher = "predictive",
		layout_signature = signature(w), name = name, world_start = load(CLOCK).format_time(start), day = 1,
		provenance = {kind = "timetable builder", notice = "Made with the timetable builder (tools/tt_builder). Not a published Indian Railways timetable.",
			source = str(doc.get("name", ""))}, services = services}
	if verify:
		var checked: Dictionary = load(BUILDER).on_shipped_railway(func(): return Pack.build(pack.duplicate(true)))
		if not checked.ok:
			findings.append(_finding("", -1, -1, "error", "game_rejects", "The game does not accept it: " + checked.reason))
			return {ok = false, pack = pack, findings = findings, error = checked.reason, calls = calls, start = start}
	return {ok = true, pack = pack, findings = findings, error = "", calls = calls, start = start}

## {ok, path, findings, error}: to_pack() written as JSON (full precision, so the
## booked minutes read back exactly).
static func write_pack(doc: Dictionary, cat, path: String, w = null, verify: bool = true) -> Dictionary:
	var made := to_pack(doc, cat, w, verify)
	if not made.ok:return {ok = false, path = path, findings = made.findings, error = made.error}
	var folder := path.get_base_dir()
	if not folder.is_empty():DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:return {ok = false, path = path, findings = made.findings, error = "Could not write " + path}
	file.store_string(JSON.stringify(made.pack, "\t", true, true) + "\n")
	file.close()
	return {ok = true, path = path, findings = made.findings, error = ""}

## Where export() writes a document's pack unless told.
static func default_pack_path(doc: Dictionary) -> String:
	return EXPORTS.path_join(day_id(str(doc.get("name", ""))) + ".pack.json")

## For the app: the pack written to `path` (default_pack_path() when empty), with
## what to do next. {ok, messages: [text], path (as the system names it), findings, error}.
static func export(doc: Dictionary, cat, path: String = "") -> Dictionary:
	if path.is_empty():path = default_pack_path(doc)
	var written := write_pack(doc, cat, path)
	var messages := []
	if not written.ok:
		messages.append("Not exported: " + written.error)
		for f: Dictionary in written.findings:
			if f.severity == "error":messages.append(f.message)
		return {ok = false, messages = messages, path = "", findings = written.findings, error = written.error}
	var where := ProjectSettings.globalize_path(path)
	messages.append("Wrote %s (%d services)." % [where, doc.services.size()])
	for f: Dictionary in written.findings:
		if f.severity == "warn" and f.kind in ["technical_stop", "reverses"]:messages.append(f.message)
	messages.append("To drive it: in the game press F5 (the service designer), Import this file, choose a service and Play selected service.")
	messages.append("To add it to the game's list of days, prepare it with saved states and install it (docs/tt-builder.md, \"Playing it in the game\").")
	return {ok = true, messages = messages, path = where, findings = written.findings, error = ""}

static func _finding(service: String, index: int, call: int, severity: String, kind: String, message: String) -> Dictionary:
	return {service = service, service_index = index, call_index = call, severity = severity, kind = kind, message = message}

## One service: {ok, data (the pack's service), calls (stop index per call), findings}.
static func _service(s: Dictionary, k: int, cat, w, by_code: Dictionary) -> Dictionary:
	var sid := str(s.id)
	var findings := []
	var klass := service_class(s, cat)
	var rake := service_rake(s, cat)
	var t = train_for(s, cat)
	var calls: Array = s.calls
	# Passes are booked times only: between two stops the game's trains take the
	# shortest way. A pass that way would miss becomes a technical stop.
	var forced := {}
	var plan := {}
	for attempt in calls.size():
		var emitted := []
		for i in calls.size():
			if not calls[i].get("pass", false) or forced.has(i):emitted.append(i)
		plan = _plan(w, t, cat, calls, emitted, by_code)
		if not plan.ok:
			var why: String = plan.error
			if forced.has(plan.call):
				why = "the shortest way between its stops does not pass %s, and it cannot stop there to run that way (%s); add a stop on the way it should take" % [cat.station(calls[plan.call].station).get("name", calls[plan.call].station), plan.error]
			findings.append(_finding(sid, k, plan.call, "error", plan.kind, "%s: %s" % [sid, why]))
			return {ok = false, data = {}, calls = [], findings = findings}
		var missed := -1
		for j in emitted.size() - 1:
			var a: int = emitted[j]; var b: int = emitted[j + 1]
			if b - a <= 1:continue
			var way: Dictionary = cat.path(calls[a].station, calls[b].station, [], plan.choice[j].out_dir, plan.choice[j + 1].dir)
			for i in range(a + 1, b):
				if not way.ok or str(calls[i].station) not in way.stations:
					missed = i; break
			if missed >= 0:break
		if missed < 0:break
		forced[missed] = true
	for i: int in forced:
		findings.append(_finding(sid, k, i, "warn", "technical_stop", "%s: the shortest way between its stops does not pass %s, so it stops there briefly (a technical stop) to run that way" % [sid, cat.station(calls[i].station).get("name", calls[i].station)]))
	var times := _times(calls, plan.emitted, cat)
	var dep0: int = times[0][1]
	var stops := []
	var stop_of := []
	stop_of.resize(calls.size())
	stop_of.fill(-1)
	var previous_offset := -1.0
	var previous_dwell := 0.0
	for j in plan.emitted.size():
		var i: int = plan.emitted[j]
		var c: Dictionary = calls[i]
		var choice: Dictionary = plan.choice[j]
		var arr: int = times[j][0]; var dep: int = times[j][1]
		var last: bool = j == plan.emitted.size() - 1
		var offset := 0.0 if j == 0 else float(arr - dep0) / 60.0
		var dwell := 0.0 if j == 0 or last else float(dep - arr) / 60.0
		# The game checks each offset against the one before plus its dwell, in floats.
		if j > 0:offset = maxf(offset, previous_offset + previous_dwell)
		if j > 0 and offset <= previous_offset:offset = previous_offset + 1.0 / 60.0
		var stop := {name = str(by_code[c.station].name), block = choice.road, direction = choice.dir, minutes_from_origin = offset, dwell_minutes = dwell}
		if not str(c.get("platform", "")).is_empty():stop.platforms = platform_numbers(by_code[c.station], choice.road)
		if forced.has(i):stop.technical = true
		if choice.reverse:
			stop.reverse = true
			var needs: float = load(REVERSAL).default_minutes(t)
			findings.append(_finding(sid, k, i, "warn", "reverses", "%s: turns round at %s (%s)" % [sid, by_code[c.station].name, "the driver changes ends" if t.can_change_ends else "the engine runs round its train"]))
			if dwell < needs:
				findings.append(_finding(sid, k, i, "error", "reverse_time", "%s: turning round at %s needs at least %d min standing; it has %s" % [sid, by_code[c.station].name, int(needs), Document.time_text(dep - arr).trim_prefix("00:") + " min"]))
				return {ok = false, data = {}, calls = [], findings = findings}
		stop_of[i] = stops.size()
		stops.append(stop)
		previous_offset = offset; previous_dwell = dwell
	var origin: String = by_code[calls[0].station].name
	var destination: String = by_code[calls[-1].station].name
	var name := str(s.get("name", "")).strip_edges()
	if name.is_empty():name = "%s - %s" % [origin, destination]
	var cap := float(s.get("speed_kmh", SPEED_KMH[klass]))
	cap = clampf(cap, 5.0, t.max_speed * 3.6)
	var data := {id = sid, name = name.left(100), stock = str(s.stock), rake = rake, priority = PRIORITY[klass], speed_limit_kmh = cap,
		scheduled_entry = true, departure = load(CLOCK).format_time(dep0), day = 1, stops = stops,
		journey = {origin = origin, destination = destination, category = CATEGORY[klass]}}
	return {ok = true, data = data, calls = stop_of, findings = findings}

## The platform numbers the dispatcher prefers for a booked platform road
## (sim/priority_dispatch.gd real_platform: the real numbers, else the road's).
static func platform_numbers(st: Dictionary, road: String) -> Array:
	var detail: Dictionary = st.get("platform_details", {}).get(road, {})
	var numbers: Array = detail.get("platform_numbers", [int(road.get_slice("_P", 1))])
	return numbers.map(func(n): return int(n))

## [arr, dep] for each emitted call: a stop's own, a forced pass's passing time, or
## one shared out by distance between the stops either side.
static func _times(calls: Array, emitted: Array, cat) -> Array:
	var out := []
	for j in emitted.size():
		var c: Dictionary = calls[emitted[j]]
		if not c.get("pass", false):
			out.append([int(c.arr) if j > 0 else int(c.dep), int(c.dep) if j < emitted.size() - 1 else int(c.arr)])
			continue
		var at := Document.first_time(c)
		if at < 0:
			# Share the run between the nearest timed calls by distance.
			var before: int = emitted[j] - 1
			while before > 0 and Document.last_time(calls[before]) < 0:before -= 1
			var after: int = emitted[j] + 1
			while after < calls.size() - 1 and Document.first_time(calls[after]) < 0:after += 1
			var t0 := Document.last_time(calls[before]); var t1 := Document.first_time(calls[after])
			var a: Dictionary = cat.path(calls[before].station, c.station)
			var b: Dictionary = cat.path(c.station, calls[after].station)
			var share: float = 0.5 if not a.ok or not b.ok or a.length_m + b.length_m <= 0 else a.length_m / (a.length_m + b.length_m)
			at = t0 + int(round((t1 - t0) * share))
		out.append([at, at])
	return out

## The road and direction of every emitted call: {ok, emitted, choice: [{road, dir
## (arriving), marker, reverse, out_dir, out_s}], error, kind, call}. Each call's
## candidates are the roads of its station (its booked platform only, when it has
## one) that take the train at a platform, each way they can be run, and at a call
## between the first and the last, turning round there; the choice is the cheapest
## chain of candidates joined by track (sim/route_distances.gd's topology), by the
## shipped day's preferences, the distance over the track only breaking ties, and
## a large cost for turning round.
static func _plan(w, t, cat, calls: Array, emitted: Array, by_code: Dictionary) -> Dictionary:
	var Berth = load(BERTH)
	var Depots = load(DEPOTS)
	var stages := []
	for j in emitted.size():
		var i: int = emitted[j]
		var c: Dictionary = calls[i]
		var st: Dictionary = by_code.get(c.station, {})
		if st.is_empty():return {ok = false, emitted = emitted, error = "no station " + c.station, kind = "unknown_station", call = i}
		var booked := str(c.get("platform", ""))
		var roads: Array = [booked] if not booked.is_empty() else st.platform_tracks
		var middle: bool = j > 0 and j < emitted.size() - 1
		var options := []
		var short := ""
		for road: String in roads:
			var detail: Dictionary = st.platform_details.get(road, {})
			if float(detail.get("platform_width", 0.0)) <= 0.0 or detail.get("storage", false):continue
			var room: float = Berth.capacity(w, road)
			if room < t.length:
				short = "%s holds %d m and the train is %d m" % [road, int(room), int(t.length)]
				continue
			for d in [1, -1]:
				if not w.graph.allows(road, d):continue
				var marker: float = Berth.marker(w, t, road, d)
				if not Berth.reason(w, t, road, marker, d).is_empty():continue
				# The shipped day's rule for a booked road (kerala_overtakes.gd _route_road):
				# its own side of the line; a loop to start from, the main line to call at;
				# then the lowest road number.
				var cost := 0.0
				if str(detail.get("lane", "")) not in ["", "D" if d > 0 else "U"]:cost += 100.0
				if (j == 0) == (str(detail.get("service", "")) == "main"):cost += 10.0
				cost += float(road.get_slice("_P", 1).to_int())
				if j == 0 and not Depots.terminal_road_compatible(w, st, road, d):cost += 100000.0
				options.append({road = road, dir = d, marker = marker, cost = cost, reverse = false, out_dir = d, out_s = marker})
				if middle and w.graph.allows(road, -d):
					options.append({road = road, dir = d, marker = marker, cost = cost + REVERSE_COST, reverse = true, out_dir = -d, out_s = marker - d * t.length})
		if options.is_empty():
			var why := short if not short.is_empty() else "no platform road there takes the train"
			return {ok = false, emitted = emitted, error = "cannot stop at %s: %s" % [st.name, why], kind = "platform_short" if not short.is_empty() else "no_road", call = i}
		stages.append(options)
	# Cheapest chain (Viterbi over the stages).
	var best := [stages[0].map(func(o): return o.cost)]
	var back := [stages[0].map(func(_o): return -1)]
	for j in range(1, stages.size()):
		var a: Dictionary = calls[emitted[j - 1]]; var b: Dictionary = calls[emitted[j]]
		var way: Dictionary = cat.path(a.station, b.station)
		var limit: float = (way.length_m if way.ok else 300000.0) * 1.5 + SEARCH_MARGIN_M
		var targets := {}
		for o: Dictionary in stages[j]:targets[o.road + "|" + str(o.dir)] = true
		var costs := []; var from := []
		for o: Dictionary in stages[j]:
			costs.append(INF); from.append(-1)
		var searched := {}
		for p in stages[j - 1].size():
			if is_inf(best[j - 1][p]):continue
			var o1: Dictionary = stages[j - 1][p]
			var source := "%s|%d|%f" % [o1.road, o1.out_dir, o1.out_s]
			if not searched.has(source):searched[source] = reach(w.graph, o1.road, o1.out_dir, o1.out_s, targets, limit)
			var reached: Dictionary = searched[source]
			for q in stages[j].size():
				var o2: Dictionary = stages[j][q]
				var key: String = o2.road + "|" + str(o2.dir)
				if not reached.has(key):continue
				var total: float = best[j - 1][p] + DISTANCE_WEIGHT * (reached[key] + absf(o2.marker - w.graph.entry_s(o2.road, o2.dir))) + o2.cost
				if total < costs[q]:
					costs[q] = total; from[q] = p
		if costs.all(func(x): return is_inf(x)):
			var hint := ""
			var booked_here := str(b.get("platform", ""))
			var booked_there := str(a.get("platform", ""))
			if not booked_here.is_empty() or not booked_there.is_empty():
				hint = "; the booked platform at %s cannot be reached that way: choose another, or leave it to the dispatcher" % by_code[b.station if not booked_here.is_empty() else a.station].name
			elif not way.ok:hint = " without turning round"
			return {ok = false, emitted = emitted, error = "no way on the track from %s to %s%s" % [by_code[a.station].name, by_code[b.station].name, hint], kind = "no_route", call = emitted[j]}
		best.append(costs); back.append(from)
	var q := 0
	for x in best[-1].size():
		if best[-1][x] < best[-1][q]:q = x
	var choice := []
	for j in range(stages.size() - 1, -1, -1):
		choice.push_front(stages[j][q])
		q = back[j][q]
	return {ok = true, emitted = emitted, choice = choice, error = "", kind = "", call = -1}

## Distances over the track from a train's head at `s` on `road` running `dir` to
## the entry of each target state ("road|dir"), as far as `limit`: the topology of
## sim/route_distances.gd (any point setting, the roads' allowed directions).
static func reach(g, road: String, dir: int, s: float, targets: Dictionary, limit: float) -> Dictionary:
	var found := {}
	var seen := {}
	var heap := []
	_push(heap, [absf(g.exit_s(road, dir) - s), road, dir])
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var key: String = top[1] + "|" + str(top[2])
		if seen.has(key):continue
		seen[key] = true
		if top[0] > limit or found.size() == targets.size():break
		for step: Array in exits(g, top[1], top[2]):
			var next: String = step[0] + "|" + str(step[1])
			if targets.has(next) and not found.has(next):found[next] = top[0]
			if not seen.has(next):_push(heap, [top[0] + g.edges[step[0]].length, step[0], step[1]])
	return found

## The edges a train can move onto out of `edge` running `dir`, with any point
## setting: [[edge, dir], ...] (as sim/route_distances.gd indexes them).
static func exits(g, edge: String, dir: int) -> Array:
	var node: String = g.exit_node(edge, dir)
	var out := []
	var candidates: Array = g.nodes[node].edges
	if g.switches.has(node):
		var sw: Dictionary = g.switches[node]
		candidates = [sw.normal, sw.reverse] if edge == sw.trunk else [sw.trunk]
	for other: String in candidates:
		if other == edge:continue
		var travel := 1 if g.edges[other].a == node else -1
		if g.allows(other, travel):out.append([other, travel])
	return out

static func _push(heap: Array, value: Array) -> void:
	heap.append(value)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if heap[parent][0] <= value[0]:break
		heap[i] = heap[parent]
		i = parent
	heap[i] = value

static func _pop(heap: Array) -> Array:
	var result: Array = heap[0]
	var tail: Array = heap.pop_back()
	if heap.is_empty():return result
	var i := 0
	while i * 2 + 1 < heap.size():
		var child := i * 2 + 1
		if child + 1 < heap.size() and heap[child + 1][0] < heap[child][0]:child += 1
		if tail[0] <= heap[child][0]:break
		heap[i] = heap[child]
		i = child
	heap[i] = tail
	return result

## The Godot console executable for a child run.
static func godot_path() -> String:
	var exe := OS.get_executable_path()
	var console := exe.replace("_win64.exe", "_win64_console.exe")
	return console if FileAccess.file_exists(console) else exe

## The arguments of the game's day preparation for a pack (tools/prepare_timetable_variant.gd):
## the shipped day's settings. `snapshots` makes the saved starts and five-minute
## states the game plays from (a long run that writes a lot); without it the run is
## a rehearsal of the whole day that writes audit.json and the traffic.
static func prepare_args(pack_path: String, output: String, delay_service: String, snapshots: bool = false) -> PackedStringArray:
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://").trim_suffix("/"), "--script", PREPARE, "--",
		"--pack=" + ProjectSettings.globalize_path(pack_path), "--predictive", "--network", "--lively", "--native-core",
		"--output=" + ProjectSettings.globalize_path(output), "--delay-service=" + delay_service])
	if snapshots:args.append("--snapshots")
	return args

## Runs the preparation on a pack and waits for it: {ok, exit_code, output (folder),
## audit (audit.json's "audit", or {}), log (text), command}.
static func prepare(pack_path: String, output: String, snapshots: bool = false) -> Dictionary:
	var pack = JSON.parse_string(FileAccess.get_file_as_string(pack_path))
	if not pack is Dictionary or pack.get("services", []).is_empty():
		return {ok = false, exit_code = -1, output = output, audit = {}, log = "Not a service pack: " + pack_path, command = ""}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var args := prepare_args(pack_path, output, str(pack.services[0].id), snapshots)
	OS.set_environment("TRAIN_GAME_NATIVE_CORE", "1")
	var lines := []
	var code := OS.execute(godot_path(), args, lines, true)
	var text := "\n".join(lines)
	var log_file := FileAccess.open(output.path_join("prepare.log"), FileAccess.WRITE)
	if log_file != null:log_file.store_string(text)
	var audit := read_audit(output)
	return {ok = code == 0 and audit.get("ok", false), exit_code = code, output = output, audit = audit, log = text,
		command = godot_path() + " " + " ".join(args)}

## The "audit" object of a preparation's audit.json, or {}.
static func read_audit(output: String) -> Dictionary:
	var path := output.path_join("audit.json")
	if not FileAccess.file_exists(path):return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data.get("audit", {}) if data is Dictionary else {}

## A folder name for a user timetable from its name: "user_" and the name's letters
## and digits, lower case.
static func day_id(name: String) -> String:
	var out := ""
	for c in name.to_lower():
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	out = "_".join(out.split("_", false)).left(40)
	return "user_" + (out if not out.is_empty() else "timetable")

## Installs a prepared folder (made with snapshots: starts/ and times/ complete) as a
## user timetable: copies it to <root>/<id>/ with the pack and day.json, the entry the
## game's hook reads. {ok, id, folder, error}.
static func install(prepared: String, pack_path: String, root: String = USER_ROOT) -> Dictionary:
	var pack = JSON.parse_string(FileAccess.get_file_as_string(pack_path))
	if not pack is Dictionary:return {ok = false, id = "", folder = "", error = "Not a service pack: " + pack_path}
	for sub in ["starts", "times"]:
		var catalogue = JSON.parse_string(FileAccess.get_file_as_string(prepared.path_join(sub).path_join("catalogue.json")))
		if not catalogue is Dictionary or not catalogue.get("complete", false):
			return {ok = false, id = "", folder = "", error = "%s/%s is not a complete prepared catalogue (prepare with snapshots)" % [prepared, sub]}
	if FileAccess.file_exists(prepared.path_join("verify-pending.json")):
		return {ok = false, id = "", folder = "", error = prepared + " still has verify-pending.json (prepare without --defer-verify)"}
	var id := day_id(str(pack.name))
	var folder := root.path_join(id)
	for sub in ["starts", "times"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder.path_join(sub)))
		var dir := DirAccess.open(prepared.path_join(sub))
		for file in dir.get_files():
			if file.ends_with(".side.bin"):continue
			var copied := DirAccess.copy_absolute(ProjectSettings.globalize_path(prepared.path_join(sub).path_join(file)), ProjectSettings.globalize_path(folder.path_join(sub).path_join(file)))
			if copied != OK:return {ok = false, id = id, folder = folder, error = "Could not copy " + file}
	DirAccess.copy_absolute(ProjectSettings.globalize_path(pack_path), ProjectSettings.globalize_path(folder.path_join("pack.json")))
	var count: int = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("starts/catalogue.json"))).services.size()
	var day := {format = "ttb-day/1", id = id, name = str(pack.name), count = count, dispatcher = str(pack.get("dispatcher", "classic")),
		description = "%s: %d services, made with the timetable builder." % [str(pack.name), count]}
	FileAccess.open(folder.path_join("day.json"), FileAccess.WRITE).store_string(JSON.stringify(day, "\t") + "\n")
	return {ok = true, id = id, folder = folder, error = ""}

## The command line's export, prepare and install (cli.gd). Returns the exit code.
static func cli(options: Dictionary, cat) -> int:
	var source := str(options.get("export", options.get("prepare", "")))
	if options.has("install") and source.is_empty():
		var installed := install(str(options.install), str(options.install).path_join("pack.json"))
		print("INSTALL ", installed)
		return 0 if installed.ok else 1
	var loaded := Document.load_file(source)
	if not loaded.ok:
		printerr(loaded.error); return 1
	var base := source.get_file().trim_suffix(Document.EXTENSION).trim_suffix(".json")
	var pack_path := str(options.get("out", "res://.local/tt_builder/" + base + ".pack.json")) if options.has("export") else str(options.get("out", "res://.local/tt_builder/" + base)).path_join("pack.json")
	var began := Time.get_ticks_msec()
	var written := write_pack(loaded.doc, cat, pack_path)
	for f: Dictionary in written.findings:
		if f.severity != "info":print("%-5s %-16s %s" % [f.severity.to_upper(), f.kind, f.message])
	if not written.ok:
		printerr("EXPORT failed: " + written.error); return 1
	print("EXPORT %s (%d services, %.1f s)" % [ProjectSettings.globalize_path(pack_path), loaded.doc.services.size(), (Time.get_ticks_msec() - began) / 1000.0])
	if not options.has("prepare"):return 0
	var output := pack_path.get_base_dir()
	began = Time.get_ticks_msec()
	var run := prepare(pack_path, output, options.has("snapshots"))
	var audit: Dictionary = run.audit
	print("PREPARE ok=%s exit=%d finished=%s/%s events=%d max_wait=%.1f min wall=%.1f s output=%s" % [run.ok, run.exit_code, audit.get("finished", "?"), audit.get("total", "?"),
		audit.get("events", []).size(), float(audit.get("maximum_wait", 0.0)) / 60.0, (Time.get_ticks_msec() - began) / 1000.0, ProjectSettings.globalize_path(output)])
	if not run.ok:print(run.log.right(3000))
	if run.ok and options.has("snapshots") and options.has("install-after"):
		print("INSTALL ", install(output, pack_path))
	return 0 if run.ok else 1
