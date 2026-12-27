extends SceneTree
## Finds where rocks can come down on the line (disruptions/kinds/chaos_rockfall.gd): pieces of double-line track with a bank of
## earth or rock on the side away from the other track, from the ground as the game draws it.
##   <godot> --headless --path . --script res://tools/find_cuttings.gd
## Writes data/scenery/cuttings.json: {edge: [[from, to: metres along it, side: 1 right-hand of its own direction or -1, height
## of the bank over the rails at 14 m, metres], ...]}. Run it again when the alignment or the ground has changed
## (tests/test_chaos.gd says when an edge is not there any more).
const OUT := "res://data/scenery/cuttings.json"
const EVERY := 25.0
const BESIDE := [9.0, 11.5, 14.0, 17.0]
const LEAST := 2.5           # metres above the rails at 14 m
const LONG := 75.0
const Lineside := preload("res://disruptions/lineside.gd")
const Slow := preload("res://disruptions/slow_orders.gd")
const Chaos := preload("res://disruptions/chaos.gd")

func _initialize() -> void: call_deferred("run")

func run() -> void:
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var w: RailWorld = preload("res://sim/service_pack.gd").blank("kerala_coast", true)
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	var found := {}; var rows := 0; var long := 0.0; var deepest := 0.0
	for edge: String in w.graph.edges:
		var e: Dictionary = w.graph.edges[edge]
		if e.allowed_dir == 0 or e.length <= 250.0 or not Slow.is_plain(w, edge, 250.0, 40.0): continue
		var open := {}
		for i in range(1, int(e.length / EVERY)):
			var s := i * EVERY
			var p := w.graph.position(edge, s)
			var right := w.graph.tangent(edge, s, 1).cross(Vector3.UP).normalized()
			for side in [-1, 1]:
				var least := INF; var at14 := 0.0
				for d: float in BESIDE:
					var q: Vector3 = p + right * side * d
					var h: float = geo.ground_at(q.x, q.z) - p.y
					if d >= 14.0: least = minf(least, h)
					if d == 14.0: at14 = h
				if least >= LEAST:
					if not open.has(side): open[side] = [s, s, side, at14]
					open[side][1] = s; open[side][3] = maxf(open[side][3], at14)
				elif open.has(side):
					_keep(w, found, edge, open[side]); open.erase(side)
		for side in open: _keep(w, found, edge, open[side])
	for edge in found:
		for row in found[edge]: rows += 1; long += row[1] - row[0]; deepest = maxf(deepest, row[3])
	var lines := []
	for edge in found: lines.append('"%s": %s' % [edge, JSON.stringify(found[edge])])
	FileAccess.open(OUT, FileAccess.WRITE).store_string("{\n" + ",\n".join(lines) + "\n}\n")
	print("CUTTINGS %d on %d pieces of track, %.1f km; the highest %.1f m" % [rows, found.size(), long / 1000.0, deepest])
	quit()

## Long enough, and not with the other track between the bank and this one.
static func _keep(w: RailWorld, found: Dictionary, edge: String, row: Array) -> void:
	if row[1] - row[0] < LONG: return
	var middle: float = (row[0] + row[1]) * .5
	var away := Chaos.side_of(w, edge, Lineside.tracks_beside(w, edge, middle))
	if away != 0 and away != row[2] or not Lineside.on_structure(w, edge, middle, 60.0).is_empty(): return
	found.get_or_add(edge, []).append([row[0], row[1], row[2], snappedf(row[3], .1)])
