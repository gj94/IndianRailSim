extends SceneTree
## Two booked trains that meet on the open line: how near do their bodies come to each other? Rides them, alone on
## the railway and as booked, and measures every coach of the one against every coach of the other, each
## on its own bogies, all the while they pass (tools/track_spacing.gd does the same by numbers for every track).
##   TRAIN_GAME_NATIVE_CORE=1 <godot> --headless --path . --script res://tools/ride_past.gd -- \
##       --pack=res://.local/planner-moved.json --pairs=L032/L025,L072/V009+3
## `+3`: the second train three minutes later than booked, so that they meet elsewhere.
## Exit code 1 when two bodies touch, or a pair does not meet at all.
const Pack := preload("res://sim/service_pack.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Spacing := preload("res://tools/track_spacing.gd")
const COACH := 24.0

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var path := ""; var pairs := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="): path = a.get_slice("=", 1)
		if a.begins_with("--pairs="): pairs = Array(a.get_slice("=", 1).split(",", false))
	Kerala.todays_railway(false)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var wrong := 0
	for pair: String in pairs:
		var second := pair.get_slice("/", 1)
		if not ride(pack, pair.get_slice("/", 0), second.get_slice("+", 0), float(second.get_slice("+", 1)) if "+" in second else 0.0): wrong += 1
	quit(0 if wrong == 0 and not pairs.is_empty() else 1)

static func _minutes(text: String) -> float:
	return float(text.get_slice(":", 0)) * 60.0 + float(text.get_slice(":", 1))

func ride(pack: Dictionary, one: String, two: String, later: float = 0.0) -> bool:
	var day := pack.duplicate(false)
	day.services = pack.services.filter(func(s): return s.id in [one, two]).map(func(s): return s.duplicate(true))
	if day.services.size() != 2: print("RIDE %s/%s: not both in the pack" % [one, two]); return false
	var early := maxf(0.0, day.services.map(func(s): return _minutes(s.departure)).min() - 5.0)
	day.day = 1; day.world_start = "%02d:%02d" % [int(early / 60.0), int(early) % 60]
	for s in day.services:
		s.day = 1
		if s.id == two and later != 0.0:
			var minutes := _minutes(s.departure) + later
			s.departure = "%02d:%02d" % [int(minutes / 60.0) % 24, int(minutes) % 60]
	var built := Pack.build(day)
	if not built.ok: print("RIDE %s/%s: %s" % [one, two, built.reason]); return false
	var w: RailWorld = built.world
	var a: Train = w.trains[one]; var b: Train = w.trains[two]
	w.dispatcher().enabled = true
	var least := INF; var where := ""; var beside := 0; var span := {}; var dt := .1; var last := w.time + 16.0 * 3600.0; var met_at := INF
	while w.time < last and w.time < met_at + 240.0:
		w.step(dt)
		if a.service_complete or b.service_complete: break
		if a.path.is_empty() or b.path.is_empty(): continue
		var heads: Vector3 = w.graph.position(a.path[0].edge, a.head_s) - w.graph.position(b.path[0].edge, b.head_s)
		dt = .1 if heads.length() < a.length + b.length + 60.0 else .25
		if heads.length() > a.length + b.length + 40.0: continue
		var cars := _cars(w, b)
		for car: Dictionary in _cars(w, a):
			for other: Dictionary in cars:
				if car.at.distance_to(other.at) > 26.0: continue
				beside += 1; met_at = minf(met_at, w.time)
				span[car.edge + " / " + other.edge] = true
				var room := Spacing._room(car.box, other.box)
				if room < least: least = room; where = "%s / %s at %.0f and %.0f km/h" % [car.edge, other.edge, a.speed * 3.6, b.speed * 3.6]
	if beside == 0: print("RIDE %s/%s never pass each other" % [one, two]); return false
	print("RIDE %s/%s+%.0f: least room between two bodies %+.2f m, on %s; %d coaches side by side looked at, tracks %s" % [one, two, later, least, where, beside, ", ".join(span.keys())])
	return least > 0.0

## Each coach's body on the ground, set on its bogies where they are on the track.
func _cars(w: RailWorld, t: Train) -> Array:
	var out := []; var half := Spacing.half_width()
	for i in int(t.length / COACH):
		var front := t.locate_behind(w.graph, COACH * i + (COACH - Spacing.PIVOTS) * .5)
		var rear := t.locate_behind(w.graph, COACH * i + (COACH + Spacing.PIVOTS) * .5)
		if front.is_empty() or rear.is_empty(): continue
		var p: Vector3 = w.graph.position(front.edge, front.s); var q: Vector3 = w.graph.position(rear.edge, rear.s)
		var m := Vector2(p.x, p.z); var n := Vector2(q.x, q.z); var middle := (m + n) * .5
		var along := (m - n).normalized() * Spacing.LONG * .5; var across := along.normalized().orthogonal() * half
		out.append({at = middle, edge = str(front.edge), box = PackedVector2Array([middle - along - across, middle + along - across, middle + along + across, middle - along + across])})
	return out
