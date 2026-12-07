extends SceneTree
## Where a service runs over points (for picking ride checks, docs/ride-dynamics.md): from a
## prepared time of the shipped day, runs the railway on and prints each set of points the
## train's head passes, straight or diverging, facing or trailing, with the clock and speed.
##   <godot> --headless --path . --script res://tools/ride_route_log.gd -- --clock=08:55
##       --train=L004 [--minutes=6] [--times=res://data/timetables/round_the_clock/times]
## The clock must be a five-minute mark of the prepared day (as Explore by time loads).
## Read-only: nothing is saved.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Contacts := preload("res://game/track_contacts.gd")
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "08:55"; var minutes := 6.0; var ids := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="): directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clock="): text = arg.trim_prefix("--clock=")
		if arg.begins_with("--minutes="): minutes = float(arg.trim_prefix("--minutes="))
		if arg.begins_with("--train="): ids = arg.trim_prefix("--train=").split(",", false)
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id = id, file = id + ".bin", clock = clock, sha256 = FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok: print("ROUTE LOAD FAILED ", restored.get("reason", "")); quit(1); return
	var w: RailWorld = restored.world
	var layout := Contacts.new(w.graph)
	var last := {}
	var until := w.clock_seconds() + minutes * 60.0
	while w.clock_seconds() < until:
		w.step(.1)
		for tid in ids:
			if not w.trains.has(tid): continue
			var t: Train = w.trains[tid]
			if t.lifecycle != "active" or t.path.is_empty(): continue
			var head: String = t.path[0].edge
			if last.get(tid, "") == head: continue
			var before: String = last.get(tid, "")
			last[tid] = head
			if before.is_empty(): print("ROUTE %s %s on %s at %.0f km/h" % [tid, w.clock_text(), head, t.speed * 3.6]); continue
			var node := ""
			for n in [w.graph.edges[head].a, w.graph.edges[head].b]:
				if n == w.graph.edges[before].a or n == w.graph.edges[before].b: node = n
			if not w.graph.switches.has(node):
				print("ROUTE %s %s %s -> %s at %.0f km/h" % [tid, w.clock_text(), before, head, t.speed * 3.6]); continue
			var sw: Dictionary = w.graph.switches[node]
			var facing: bool = before == sw.trunk
			var branch: String = head if facing else before
			var diverging := false
			for j in layout.junctions.get(branch, []):
				if j.node == node: diverging = j.get("diverging", false)
			print("ROUTE %s %s POINTS %s %s %s (%s -> %s) at %.0f km/h" % [tid, w.clock_text(), node, "facing" if facing else "trailing",
				"DIVERGING" if diverging else "straight", before, head, t.speed * 3.6])
	quit(0)
